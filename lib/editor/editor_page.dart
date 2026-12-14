import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app.dart';
import '../core/exporters.dart';
import '../core/library.dart';
import '../core/settings.dart';
import '../core/shortcuts.dart';
import '../core/theme.dart';
import '../ui/adaptive.dart';
import '../l10n/app_localizations.dart';
import '../ui/commands_page.dart';
import '../ui/export_dialog.dart';
import '../ui/labels.dart';
import '../ui/shape_painting.dart';
import 'cad_canvas.dart';
import 'command_bar.dart';
import 'document_files.dart';
import 'editor_controller.dart';
import 'editor_widgets.dart';
import 'rulers.dart';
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
  SettingsController? _settings;
  DocumentFiles? _files;
  ExportOptions _exportOptions = const ExportOptions();
  Timer? _saveTimer;
  bool _dirty = false;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onKey);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_controller != null) return;
    final scope = AppScope.of(context);
    _library = scope.library;
    _settings = scope.settings;
    final doc = _library!.loadDocument(widget.documentId);
    if (doc != null) {
      _controller = EditorController(
        doc,
        onChanged: _scheduleSave,
        onPrefsChanged: _savePrefs,
      )..applyPrefs(scope.settings.editorPrefs);
      _controller!.onHelp = () {
        if (mounted) showCommandsPage(context);
      };
      _files = DocumentFiles(
        controller: _controller!,
        library: scope.library,
        settings: scope.settings,
        files: scope.files,
        onEvent: _onFileEvent,
        layerName: (i) => layerDisplayName(AppLocalizations.of(context)!, doc, i),
        dimText: (dim) => dimLabeler(
          _controller!.document.unit,
          Localizations.localeOf(context).toLanguageTag(),
        )(dim),
      );
      _controller!.onFileCommand = _onFileCommand;
    }
  }

  void _onFileEvent(FileEvent event, [String? detail]) {
    if (!mounted) return;
    final l = AppLocalizations.of(context)!;
    final text = switch (event) {
      FileEvent.saved => l.fileSaved(detail ?? ''),
      FileEvent.saveFailed => l.fileSaveFailed,
      FileEvent.exported => l.fileExported(detail ?? ''),
      FileEvent.exportFailed => l.fileExportFailed,
      FileEvent.pngTooLarge => l.filePngTooLarge(detail ?? ''),
    };
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  void _onFileCommand(FileCommand command, List<String> args, bool? onOff) {
    final files = _files;
    final settings = _settings;
    if (files == null || settings == null) return;
    switch (command) {
      case FileCommand.save:
        files.save();
      case FileCommand.saveAs:
        files.saveAs();
      case FileCommand.autosave:
        settings.setAutosave(onOff ?? !settings.autosave);
      case FileCommand.export:
        final format = args.isEmpty
            ? null
            : ExportFormat.values.where((f) => f.name == args.first).firstOrNull;
        if (format == null) {
          _exportDialog();
        } else {
          files.export(_exportOptions.copyWith(format: format));
        }
    }
  }

  Future<void> _exportDialog() async {
    final controller = _controller;
    final files = _files;
    if (controller == null || files == null) return;
    final options = await showExportDialog(
      context,
      initial: _exportOptions,
      hasSelection: controller.selectionCount > 0,
      hasPerspective: controller.perspective != null,
    );
    if (options == null) return;
    _exportOptions = options;
    await files.export(options);
  }

  void _savePrefs() {
    final controller = _controller;
    if (controller != null) _settings?.saveEditorPrefs(controller.prefsToJson());
  }

  /// Atalhos de teclado configuráveis. Só agem quando o editor é a tela da
  /// frente e o foco não está num campo de texto.
  bool _onKey(KeyEvent event) {
    if (event is KeyUpEvent) return false;
    final controller = _controller;
    final settings = _settings;
    if (controller == null || settings == null || !mounted) return false;
    if (!(ModalRoute.of(context)?.isCurrent ?? false)) return false;

    final focusContext = FocusManager.instance.primaryFocus?.context;
    if (focusContext != null &&
        (focusContext.widget is EditableText ||
            focusContext.findAncestorWidgetOfExactType<EditableText>() != null)) {
      return false;
    }

    final combo = KeyCombo.fromEvent(event);
    if (combo == null) return false;

    // Polilinha em andamento: Enter conclui, C fecha, Backspace volta um vértice.
    if (controller.tool == Tool.polyline && controller.pendingPoints.isNotEmpty) {
      final plain = !combo.ctrl && !combo.alt && !combo.shift;
      if (plain && _isEnter(combo.key)) {
        if (event is KeyDownEvent) controller.finishPolyline();
        return true;
      }
      if (plain && combo.key == LogicalKeyboardKey.keyC) {
        if (event is KeyDownEvent) controller.finishPolyline(closed: true);
        return true;
      }
      if (plain && combo.key == LogicalKeyboardKey.backspace) {
        controller.removeLastVertex();
        return true;
      }
    }

    // Enter abre a barra de comandos.
    if (_isEnter(combo.key) && !combo.ctrl && !combo.alt && !combo.shift) {
      if (event is KeyDownEvent) controller.openCommandBar();
      return true;
    }

    final action = settings.shortcuts.actionFor(combo);
    if (action == null) return false;
    _perform(action, controller);
    return true;
  }

  bool _isEnter(LogicalKeyboardKey key) =>
      key == LogicalKeyboardKey.enter || key == LogicalKeyboardKey.numpadEnter;

  void _perform(AppAction action, EditorController c) {
    switch (action) {
      case AppAction.save:
        _files?.save();
      case AppAction.saveAs:
        _files?.saveAs();
      case AppAction.exportFile:
        _exportDialog();
      case AppAction.toolArc:
        c.setTool(Tool.arc);
      case AppAction.toolPolyline:
        c.setTool(Tool.polyline);
      case AppAction.toolBrush:
        c.setTool(Tool.brush);
      case AppAction.toolPerspective:
        c.setTool(Tool.perspective);
      case AppAction.toolOffset:
        c.setTool(Tool.offset);
      case AppAction.toolDimension:
        c.setDimKind(c.dimKind);
      case AppAction.toolSelect:
        c.setTool(Tool.select);
      case AppAction.toolLine:
        c.setTool(Tool.line);
      case AppAction.toolRect:
        c.setTool(Tool.rect);
      case AppAction.toolCircle:
        c.setTool(Tool.circle);
      case AppAction.toolPan:
        c.setTool(Tool.pan);
      case AppAction.undo:
        c.undo();
      case AppAction.redo:
        c.redo();
      case AppAction.deleteSelection:
        c.deleteSelected();
      case AppAction.selectAll:
        c.selectAll();
      case AppAction.clearSelection:
        // Esc: primeiro cancela a operação em andamento, depois volta à
        // seleção e, por fim, limpa a seleção.
        if (c.cancelPending()) break;
        if (c.tool != Tool.select) {
          c.setTool(Tool.select);
        } else {
          c.clearSelection();
        }
      case AppAction.zoomIn:
        c.zoomBy(1.25);
      case AppAction.zoomOut:
        c.zoomBy(0.8);
      case AppAction.fitView:
        c.fit(c.viewSize);
      case AppAction.toggleRulers:
        c.toggleRulers();
      case AppAction.toggleGrid:
        c.toggleSnapGrid();
      case AppAction.togglePoints:
        c.toggleSnapPoints();
      case AppAction.toggleOrtho:
        c.toggleOrtho();
    }
  }

  void _scheduleSave() {
    _files?.documentChanged();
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
    HardwareKeyboard.instance.removeHandler(_onKey);
    // Não notifica ouvintes durante o descarte da árvore de widgets.
    _saveNow(notify: false);
    _files?.dispose();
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

          return Scaffold(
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
                    files: _files,
                    onExport: _exportDialog,
                  ),
                  Expanded(child: _body(context, controller, formFactor)),
                ],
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
                  Expanded(
                    child: RulerFrame(
                      controller: controller,
                      child: Stack(
                        children: [
                          Positioned.fill(child: CadCanvas(controller: controller)),
                          Positioned.fill(
                            child: CanvasOverlays(
                              controller: controller,
                              topInset: 10,
                              bottomInset: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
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
    return RulerFrame(
      controller: controller,
      child: Stack(
      children: [
        Positioned.fill(child: CadCanvas(controller: controller)),
        Positioned.fill(
          child: CanvasOverlays(controller: controller, topInset: 52, bottomInset: 52),
        ),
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
      ),
    );
  }
}

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app.dart';
import '../core/exporters.dart';
import '../core/geometry.dart';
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
import '../ui/sk_icons.dart';
import 'cad_canvas.dart';
import 'command_bar.dart';
import 'document_files.dart';
import 'editor_controller.dart';
import 'left_panel.dart';
import 'phone_layout.dart';
import 'properties.dart';
import 'snap_options.dart';
import 'ribbon.dart';
import 'rulers.dart';
import 'status_bar.dart';
import 'tool_actions.dart';
import 'top_bar.dart';

/// Editor de desenho. Layouts:
/// - computador: faixa de ferramentas em cima, painéis fixos dos dois lados,
///   linha de comando e barra de status embaixo;
/// - tablet: a mesma faixa, com painéis que abrem por cima do desenho;
/// - celular: ferramentas e abas embaixo (em pé) ou à esquerda (deitado).
class EditorPage extends StatefulWidget {
  const EditorPage({super.key, required this.documentId});

  final String documentId;

  @override
  State<EditorPage> createState() => _EditorPageState();
}

class _EditorPageState extends State<EditorPage> {
  static const _saveDelay = Duration(milliseconds: 600);

  final _canvasKey = GlobalKey();
  EditorController? _controller;
  LibraryController? _library;
  SettingsController? _settings;
  DocumentFiles? _files;
  EditorTabs? _tabs;
  EditorSheet? _sheet;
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
      );
      final prefs = scope.settings.editorPrefs;
      // No toque as réguas começam escondidas, até a pessoa escolher.
      if (!prefs.containsKey('rulers') && formFactor(context).touch) {
        _controller!.showRulers = false;
      }
      _controller!.applyPrefs(prefs);
      _tabs = EditorTabs(_controller!);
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

    // Enter termina a sequência de linhas, confirma a seleção da modificação
    // ou, sem nada disso, abre a barra de comandos.
    if (_isEnter(combo.key) && !combo.ctrl && !combo.alt && !combo.shift) {
      if (event is KeyDownEvent && !controller.finishLine() && !controller.confirmTransformPick()) {
        controller.openCommandBar();
      }
      return true;
    }

    // Digitar um número durante a modificação abre a barra já com ele.
    if (controller.tool.isTransform && !combo.ctrl && !combo.alt && event is KeyDownEvent) {
      final ch = event.character;
      if (ch != null && RegExp(r'^[\d\-,.]$').hasMatch(ch) && !controller.transformPicking) {
        controller.openCommandBar(seed: ch);
        return true;
      }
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
      case AppAction.toolMove:
        c.setTool(Tool.move);
      case AppAction.toolCopy:
        c.setTool(Tool.copy);
      case AppAction.toolRotate:
        c.setTool(Tool.rotate);
      case AppAction.toolMirror:
        c.setTool(Tool.mirror);
      case AppAction.toolScale:
        c.setTool(Tool.scale);
      case AppAction.copyClipboard:
        c.copySelection();
      case AppAction.paste:
        c.startPaste();
      case AppAction.duplicate:
        c.duplicateSelection();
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
      case AppAction.dimAligned:
        c.setDimKind(DimKind.aligned);
      case AppAction.dimHorizontal:
        c.setDimKind(DimKind.horizontal);
      case AppAction.dimVertical:
        c.setDimKind(DimKind.vertical);
      case AppAction.dimRadius:
        c.setDimKind(DimKind.radius);
      case AppAction.dimDiameter:
        c.setDimKind(DimKind.diameter);
      case AppAction.dimAngular:
        c.setDimKind(DimKind.angular);
      case AppAction.vertexInsert:
        c.insertVertex();
      case AppAction.vertexRemove:
        c.removeVertex();
      case AppAction.toggleShowGrid:
        c.toggleShowGrid();
      case AppAction.togglePerspective:
        c.togglePerspective();
      case AppAction.toggleLeftPanel:
        c.toggleLeftPanel();
      case AppAction.toggleRightPanel:
        c.toggleRightPanel();
      case AppAction.toggleEndpoint:
        c.toggleSnapEndpoint();
      case AppAction.toggleMidpoint:
        c.toggleSnapMidpoint();
      case AppAction.toggleCenter:
        c.toggleSnapCenter();
      case AppAction.toggleIntersection:
        c.toggleSnapIntersection();
      case AppAction.snapOptions:
        showSnapOptionsDialog(context, c);
    }
  }

  /// Troca o desenho aberto por outro da biblioteca.
  void _openDrawing(String id) {
    if (id == widget.documentId) return;
    _saveNow();
    Navigator.of(context).pushReplacement(
      PageRouteBuilder<void>(
        pageBuilder: (_, __, ___) => EditorPage(documentId: id),
        transitionDuration: Duration.zero,
      ),
    );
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
    _tabs?.dispose();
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
        body: const Center(child: SkIconView(SkIcon.warning, size: 40)),
      );
    }

    final format = formFactor(context);
    final actions = EditorActions(
      controller: controller,
      tabs: _tabs!,
      files: _files!,
      onExport: _exportDialog,
      sheet: _sheet,
      onSheet: (sheet) => setState(() => _sheet = _sheet == sheet ? null : sheet),
    );
    return PopScope(
      canPop: true,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) _saveNow();
      },
      child: Scaffold(
        backgroundColor: CadColors.of(context).panel,
        body: SafeArea(
          child: switch (format) {
            FormFactor.desktop => _desktop(actions),
            FormFactor.tablet => _tablet(actions),
            FormFactor.phonePortrait || FormFactor.phoneLandscape => PhoneEditor(
                actions: actions,
                canvas: _canvas(controller),
                landscape: format == FormFactor.phoneLandscape,
              ),
          },
        ),
      ),
    );
  }

  /// O desenho com as réguas e as opções da ferramenta por cima. A chave mantém
  /// o estado quando a tela gira.
  Widget _canvas(EditorController controller) => RulerFrame(
        key: _canvasKey,
        controller: controller,
        child: Stack(
          children: [
            Positioned.fill(child: CadCanvas(controller: controller)),
            Positioned.fill(child: CanvasOverlays(controller: controller)),
          ],
        ),
      );

  Widget _desktop(EditorActions actions) {
    final controller = actions.controller;
    return Column(
      children: [
        EditorTopBar(actions: actions),
        Ribbon(actions: actions),
        Expanded(
          child: ListenableBuilder(
            listenable: controller,
            builder: (context, _) => Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (controller.showLeftPanel) ...[
                  SizedBox(
                    width: 240,
                    child: LeftPanel(controller: controller, onOpenDrawing: _openDrawing),
                  ),
                  const VerticalDivider(width: 1),
                ],
                Expanded(
                  key: const ValueKey('drawing'),
                  child: Column(
                    children: [
                      Expanded(child: _canvas(controller)),
                      CommandLine(controller: controller),
                    ],
                  ),
                ),
                if (controller.showRightPanel) ...[
                  const VerticalDivider(width: 1),
                  SizedBox(width: 264, child: PropertiesPanel(controller: controller)),
                ],
              ],
            ),
          ),
        ),
        EditorStatusBar(controller: controller),
      ],
    );
  }

  Widget _tablet(EditorActions actions) {
    final controller = actions.controller;
    final sheet = actions.sheet;
    final portrait = MediaQuery.orientationOf(context) == Orientation.portrait;
    return Column(
      children: [
        EditorTopBar(actions: actions),
        Ribbon(actions: actions),
        Expanded(
          child: Stack(
            children: [
              Positioned.fill(child: _canvas(controller)),
              // Camadas à esquerda; propriedades à direita ou, com o tablet em
              // pé, numa folha embaixo.
              if (sheet == EditorSheet.properties && portrait)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: BottomSheetSurface(
                    maxHeightFactor: 0.4,
                    child: sheetContent(actions, EditorSheet.properties, twoColumns: true),
                  ),
                )
              else if (sheet != null)
                Positioned(
                  left: sheet == EditorSheet.layers ? 0 : null,
                  right: sheet == EditorSheet.layers ? null : 0,
                  top: 0,
                  bottom: 0,
                  width: 296,
                  child: SidePanelSurface(child: sheetContent(actions, sheet)),
                ),
            ],
          ),
        ),
        EditorStatusBar(controller: controller),
      ],
    );
  }
}

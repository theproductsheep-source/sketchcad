import 'package:flutter/material.dart';

import 'core/file_service.dart';
import 'core/library.dart';
import 'core/settings.dart';
import 'core/theme.dart';
import 'l10n/app_localizations.dart';
import 'ui/adaptive.dart';
import 'ui/home_page.dart';

/// Dá acesso às configurações e à biblioteca de desenhos em qualquer tela.
class AppScope extends InheritedWidget {
  const AppScope({
    super.key,
    required this.settings,
    required this.library,
    required this.files,
    required super.child,
  });

  final SettingsController settings;
  final LibraryController library;
  final FileService files;

  static AppScope of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, 'AppScope não encontrado acima deste contexto');
    return scope!;
  }

  @override
  bool updateShouldNotify(AppScope oldWidget) =>
      settings != oldWidget.settings || library != oldWidget.library || files != oldWidget.files;
}

class SketchCadApp extends StatelessWidget {
  const SketchCadApp({
    super.key,
    required this.settings,
    required this.library,
    this.files = const SystemFileService(),
  });

  final SettingsController settings;
  final LibraryController library;
  final FileService files;

  @override
  Widget build(BuildContext context) {
    return AppScope(
      settings: settings,
      library: library,
      files: files,
      child: ListenableBuilder(
        listenable: settings,
        builder: (context, _) => MaterialApp(
          title: 'SketchCAD',
          debugShowCheckedModeBanner: false,
          locale: settings.locale,
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          theme: buildTheme(Brightness.light),
          darkTheme: buildTheme(Brightness.dark),
          themeMode: settings.themeMode,
          // Nas telas de toque, os controles do tema são maiores.
          builder: (context, child) => formFactor(context).touch
              ? Theme(
                  data: buildTheme(Theme.of(context).brightness, touch: true),
                  child: child!,
                )
              : child!,
          home: const HomePage(),
        ),
      ),
    );
  }
}

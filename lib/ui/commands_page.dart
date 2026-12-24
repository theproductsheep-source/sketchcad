import 'package:flutter/material.dart';

import '../app.dart';
import '../core/commands.dart';
import '../core/theme.dart';
import '../l10n/app_localizations.dart';
import 'controls.dart';
import 'labels.dart';
import 'sk_icons.dart';

/// Abre a janela de comandos.
Future<void> showCommandsPage(BuildContext context) =>
    showDialog<void>(context: context, builder: (_) => const CommandsPage());

/// Explica como usar a linha de comando e lista cada comando: nome,
/// abreviação, o que faz, exemplo e atalho de teclado. Lê da mesma tabela que
/// a linha de comando usa.
class CommandsPage extends StatefulWidget {
  const CommandsPage({super.key});

  @override
  State<CommandsPage> createState() => _CommandsPageState();
}

class _CommandsPageState extends State<CommandsPage> {
  String _query = '';

  bool _matches(AppLocalizations l, CommandDef def) {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return true;
    if (def.allNames.any((n) => n.contains(q))) return true;
    return commandDescription(l, def.id).toLowerCase().contains(q);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final c = CadColors.of(context);
    final store = AppScope.of(context).settings.shortcuts;
    final header = SkText.label.copyWith(color: c.muted);

    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final shown = [for (final d in commandTable) if (_matches(l, d)) d];
        return SkDialog(
          title: l.commandsTitle,
          width: 920,
          scroll: false,
          actions: [
            FilledButton(onPressed: () => Navigator.pop(context), child: Text(l.close)),
          ],
          child: LayoutBuilder(
            builder: (context, box) {
              final wide = box.maxWidth >= 620;
              final howTo = [
                if (_query.trim().isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(l.commandsHowBody, style: SkText.body.copyWith(color: c.muted)),
                  ),
              ];
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    decoration: searchDecoration(context, l.commandsSearchHint),
                    onChanged: (v) => setState(() => _query = v),
                  ),
                  if (wide) ...[
                    ...howTo,
                    const SizedBox(height: 12),
                    _Columns(
                      name: Text(l.commandsColCommand, style: header),
                      abbr: Text(l.commandsColAbbr, style: header),
                      what: Text(l.commandsColWhat, style: header),
                      example: Text(l.commandsColExample, style: header),
                      shortcut: Text(l.commandsColShortcut, style: header),
                    ),
                    const SizedBox(height: 8),
                    const Divider(),
                  ],
                  Expanded(
                    child: ListView(
                      children: [
                        if (!wide) ...howTo,
                        if (shown.isEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 32),
                            child: Center(
                              child: Text(
                                l.commandsNone,
                                style: SkText.body.copyWith(color: c.muted),
                              ),
                            ),
                          ),
                        for (final group in CommandGroup.values)
                          if (shown.any((d) => d.group == group)) ...[
                            Padding(
                              padding: const EdgeInsets.only(top: 16, bottom: 4),
                              child: Text(commandGroupLabel(l, group), style: SkText.tab),
                            ),
                            for (final def in shown.where((d) => d.group == group))
                              _CommandRow(
                                def: def,
                                wide: wide,
                                shortcut: def.shortcut == null
                                    ? ''
                                    : store
                                        .bindingsOf(def.shortcut!)
                                        .map((k) => k.label)
                                        .join(' / '),
                              ),
                          ],
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        );
      },
    );
  }
}

/// Campo de busca com a lupa.
InputDecoration searchDecoration(BuildContext context, String hint) => InputDecoration(
      hintText: hint,
      prefixIcon: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: SkIconView(SkIcon.search, size: 20, color: CadColors.of(context).stroke),
      ),
      prefixIconConstraints: const BoxConstraints(),
    );

class _Columns extends StatelessWidget {
  const _Columns({
    required this.name,
    required this.abbr,
    required this.what,
    required this.example,
    required this.shortcut,
  });

  final Widget name;
  final Widget abbr;
  final Widget what;
  final Widget example;
  final Widget shortcut;

  @override
  Widget build(BuildContext context) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 100, child: name),
          SizedBox(width: 56, child: abbr),
          Expanded(child: what),
          const SizedBox(width: 12),
          SizedBox(width: 110, child: example),
          SizedBox(
            width: 140,
            child: Align(alignment: Alignment.topRight, child: shortcut),
          ),
        ],
      );
}

class _CommandRow extends StatelessWidget {
  const _CommandRow({required this.def, required this.shortcut, required this.wide});

  final CommandDef def;
  final String shortcut;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final muted = SkText.body.copyWith(color: CadColors.of(context).muted);
    final small = SkText.label.copyWith(color: CadColors.of(context).muted);
    final name = Text(def.name, style: SkText.strong);
    final what = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(commandDescription(l, def.id)),
        if (def.alt.isNotEmpty)
          Text('${l.commandsAlsoNamed}: ${def.alt.join(', ')}', style: small),
        if (!wide && def.example != null)
          Text('${l.commandsColExample}: ${def.example}', style: small),
      ],
    );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: wide
          ? _Columns(
              name: name,
              abbr: Text(def.abbr ?? '—', style: muted),
              what: what,
              example: Text(def.example ?? '—', style: muted),
              shortcut: Text(shortcut.isEmpty ? '—' : shortcut, style: small),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    name,
                    const SizedBox(width: 8),
                    Text(def.abbr ?? '', style: muted),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(shortcut, style: small, textAlign: TextAlign.end),
                    ),
                  ],
                ),
                what,
              ],
            ),
    );
  }
}

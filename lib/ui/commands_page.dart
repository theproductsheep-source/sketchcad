import 'package:flutter/material.dart';

import '../app.dart';
import '../core/commands.dart';
import '../core/theme.dart';
import '../l10n/app_localizations.dart';
import 'labels.dart';

/// Abre a página de comandos.
Future<void> showCommandsPage(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const CommandsPage()));

/// Explica como usar a barra de comandos e lista cada comando: nome,
/// abreviação, o que faz, exemplo e atalho de teclado. Lê da mesma tabela
/// que a barra de comandos usa.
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

    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final shown = [for (final d in commandTable) if (_matches(l, d)) d];
        return Scaffold(
          backgroundColor: c.bg,
          appBar: AppBar(title: Text(l.commandsTitle)),
          body: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 860),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                children: [
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: c.accentTint,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l.commandsHowTitle,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: c.accent,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(l.commandsHowBody, style: const TextStyle(fontSize: 13, height: 1.5)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    decoration: InputDecoration(
                      isDense: true,
                      prefixIcon: const Icon(Icons.search, size: 20),
                      hintText: l.commandsSearchHint,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    onChanged: (v) => setState(() => _query = v),
                  ),
                  if (shown.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 32),
                      child: Center(
                        child: Text(l.commandsNone, style: TextStyle(color: c.muted)),
                      ),
                    ),
                  for (final group in CommandGroup.values)
                    if (shown.any((d) => d.group == group)) ...[
                      Padding(
                        padding: const EdgeInsets.only(top: 18, bottom: 2),
                        child: Text(
                          commandGroupLabel(l, group),
                          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                        ),
                      ),
                      for (final def in shown.where((d) => d.group == group))
                        _CommandRow(
                          def: def,
                          shortcut: def.shortcut == null
                              ? null
                              : store.bindingsOf(def.shortcut!).map((k) => k.label).join(' / '),
                        ),
                    ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _CommandRow extends StatelessWidget {
  const _CommandRow({required this.def, required this.shortcut});

  final CommandDef def;
  final String? shortcut;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final c = CadColors.of(context);
    const mono = 'monospace';

    final name = Text(
      def.name,
      style: TextStyle(
        fontFamily: mono,
        fontSize: 13.5,
        fontWeight: FontWeight.w700,
        color: c.accent,
      ),
    );
    final abbr = def.abbr == null
        ? null
        : Text(def.abbr!, style: TextStyle(fontFamily: mono, fontSize: 12.5, color: c.muted));
    final what = Text(commandDescription(l, def.id), style: const TextStyle(fontSize: 13));
    final example = def.example == null
        ? null
        : Text(def.example!, style: TextStyle(fontFamily: mono, fontSize: 12, color: c.muted));
    final key = (shortcut == null || shortcut!.isEmpty)
        ? null
        : Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
            decoration: BoxDecoration(
              border: Border.all(color: c.line),
              borderRadius: BorderRadius.circular(5),
            ),
            child: Text(shortcut!, style: TextStyle(fontSize: 11, color: c.muted)),
          );
    final alsoNamed = def.alt.isEmpty
        ? null
        : Text(
            '${l.commandsAlsoNamed}: ${def.alt.join(', ')}',
            style: TextStyle(fontSize: 11, color: c.muted),
          );

    return Container(
      margin: const EdgeInsets.only(top: 6),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      decoration: BoxDecoration(
        color: c.panel,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: c.line, width: 0.5),
      ),
      child: LayoutBuilder(
        builder: (context, box) {
          if (box.maxWidth >= 620) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(width: 120, child: name),
                SizedBox(width: 56, child: abbr ?? const SizedBox.shrink()),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [what, if (alsoNamed != null) alsoNamed],
                  ),
                ),
                SizedBox(width: 110, child: example ?? const SizedBox.shrink()),
                SizedBox(
                  width: 96,
                  child: Align(alignment: Alignment.centerRight, child: key ?? const Text('—')),
                ),
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  name,
                  const SizedBox(width: 10),
                  if (abbr != null) abbr,
                  const Spacer(),
                  if (key != null) key,
                ],
              ),
              const SizedBox(height: 4),
              what,
              if (example != null) ...[const SizedBox(height: 2), example],
              if (alsoNamed != null) ...[const SizedBox(height: 2), alsoNamed],
            ],
          );
        },
      ),
    );
  }
}

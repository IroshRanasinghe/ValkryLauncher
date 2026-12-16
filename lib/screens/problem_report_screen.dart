import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../services/extra_bridge.dart';
import '../services/more_bridge.dart';
import '../services/problem_log.dart';
import '../widgets/dash_card.dart';

/// Settings → App → Report a problem. The driver sees what is in the report
/// and sends it with an app of their choice.
class ProblemReportScreen extends StatefulWidget {
  const ProblemReportScreen({super.key});

  @override
  State<ProblemReportScreen> createState() => _ProblemReportScreenState();
}

class _ProblemReportScreenState extends State<ProblemReportScreen> {
  final _what = TextEditingController();
  List<Map<String, dynamic>>? _problems;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _what.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final p = await Extra.problems();
    if (mounted) setState(() => _problems = p);
  }

  Future<void> _send() async {
    final messenger = ScaffoldMessenger.of(context);
    if (!await More.share(await ProblemLog.report(_what.text))) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('No app here can send it. Save it to a file instead.'),
        ),
      );
    }
  }

  Future<void> _save() async {
    final messenger = ScaffoldMessenger.of(context);
    final ok = await Extra.saveDocument(
      'car_launcher_problem.txt',
      await ProblemLog.report(_what.text),
      type: 'text/plain',
    );
    if (ok) {
      messenger.showSnackBar(const SnackBar(content: Text('Report saved')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    final problems = _problems;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  IconButton(
                    iconSize: 30,
                    tooltip: 'Back',
                    icon: const Icon(Icons.arrow_back_rounded),
                    onPressed: () => Navigator.pop(context),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Report a problem',
                      style: t.headlineMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.save_alt_rounded),
                    label: const Text('Save to a file'),
                    onPressed: _save,
                  ),
                  const SizedBox(width: 10),
                  FilledButton.icon(
                    icon: const Icon(Icons.send_rounded),
                    label: const Text('Send'),
                    onPressed: _send,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _what,
                maxLines: 2,
                textCapitalization: TextCapitalization.sentences,
                style: const TextStyle(fontSize: 18),
                decoration: const InputDecoration(
                  labelText: 'What happened? (optional)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'The report holds your words, the app and Android version, the '
                'unit\'s model and the problems below. It is only sent when '
                'you press Send and choose an app.',
                style: t.bodyMedium?.copyWith(color: muted),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  const Expanded(child: CardLabel('Noted on this unit')),
                  if (problems != null && problems.isNotEmpty)
                    TextButton(
                      onPressed: () async {
                        await Extra.clearProblems();
                        await _load();
                      },
                      child: const Text('Clear'),
                    ),
                ],
              ),
              Expanded(
                child: problems == null
                    ? const SizedBox()
                    : problems.isEmpty
                    ? Center(
                        child: Text(
                          'No crashes or errors noted',
                          style: t.titleMedium?.copyWith(color: muted),
                        ),
                      )
                    : ListView(children: [for (final p in problems) _tile(p)]),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tile(Map<String, dynamic> p) {
    final text = p['text'] as String;
    final when = DateFormat(
      'd MMM, HH:mm',
    ).format(DateTime.fromMillisecondsSinceEpoch(p['time'] as int));
    final n = p['count'] as int;
    return ExpansionTile(
      leading: Icon(Icons.error_outline_rounded, color: accent),
      title: Text(
        text.isEmpty ? p['kind'] as String : text.split('\n').first,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text('${p['kind']} · $when${n > 1 ? ' · $n times' : ''}'),
      childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SelectableText(
          text,
          style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
        ),
      ],
    );
  }
}

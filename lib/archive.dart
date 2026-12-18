import 'dart:io';
import 'dart:math';
import 'package:flutter/cupertino.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'plots.dart';
import 'sensors.dart';

Future<Directory> folder() async => Directory(
  '${(await getApplicationDocumentsDirectory()).path}/sessions',
).create(recursive: true);

Future<File> newFile(Instrument sensor, bool demo) async {
  final file = File(
    '${(await folder()).path}/${DateTime.now().millisecondsSinceEpoch}_${sensor.name}_${demo ? "simulation" : "device"}.csv',
  );
  return file.writeAsString('\uFEFF${sensor.header}\r\n');
}

Future<void> message(BuildContext context, String text) =>
    showCupertinoDialog<void>(
      context: context,
      builder: (ctx) => CupertinoAlertDialog(
        title: Text(text),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('OK'),
          ),
        ],
      ),
    );

Future<void> share(BuildContext context, File file) async {
  final box = context.findRenderObject() as RenderBox;
  try {
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: 'text/csv')],
        sharePositionOrigin: box.localToGlobal(Offset.zero) & box.size,
      ),
    );
  } catch (_) {
    if (context.mounted) {
      await message(context, 'Could not open sharing. Try again.');
    }
  }
}

class Archive extends StatelessWidget {
  const Archive({super.key});
  Future<List<File>> files() async {
    final list = await (await folder())
        .list()
        .where((f) => f is File && f.path.endsWith('.csv'))
        .cast<File>()
        .toList();
    return list..sort((a, b) => b.path.compareTo(a.path));
  }

  @override
  Widget build(BuildContext context) => CupertinoPageScaffold(
    navigationBar: const CupertinoNavigationBar(middle: Text('Recordings')),
    child: SafeArea(
      child: FutureBuilder(
        future: files(),
        builder: (context, state) {
          if (state.hasError) {
            return const Center(child: Text('Cannot read recordings.'));
          }
          if (!state.hasData) {
            return const Center(child: CupertinoActivityIndicator());
          }
          if (state.data!.isEmpty) {
            return const Center(child: Text('No recordings yet'));
          }
          return ListView(
            children: [for (final f in state.data!) Session(file: f)],
          );
        },
      ),
    ),
  );
}

class Session extends StatefulWidget {
  const Session({super.key, required this.file});
  final File file;
  @override
  State<Session> createState() => _SessionState();
}

class _SessionState extends State<Session> {
  List<Sample>? data;
  int axis = 0;
  bool deleted = false;
  Future<void> open() async {
    if (data != null) {
      setState(() => data = null);
      return;
    }
    try {
      final lines = await widget.file.readAsLines();
      final samples = [
        for (final l in lines.skip(1))
          if (l.isNotEmpty)
            Sample(
              DateTime.parse(l.split(',').first),
              l.split(',').skip(3).map(double.parse).toList(),
            ),
      ];
      if (samples.isEmpty) throw const FormatException();
      if (mounted) setState(() => data = samples);
    } catch (_) {
      if (mounted) await message(context, 'No readable samples.');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (deleted) return const SizedBox.shrink();
    final parts = widget.file.uri.pathSegments.last.split('.').first.split('_');
    final sensor = Instrument.values.byName(parts[1]);
    final date = DateTime.fromMillisecondsSinceEpoch(
      int.parse(parts.first),
    ).toString().split('.').first;
    final samples = data;
    return Container(
      margin: const EdgeInsets.fromLTRB(14, 14, 14, 0),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: panel,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: CupertinoButton(
                  padding: EdgeInsets.zero,
                  alignment: Alignment.centerLeft,
                  onPressed: open,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${sensor.title} · ${parts.last}', style: style(15)),
                      Text(date, style: style(13, color: muted)),
                    ],
                  ),
                ),
              ),
              CupertinoButton(
                onPressed: open,
                child: Icon(
                  samples == null
                      ? CupertinoIcons.chart_bar
                      : CupertinoIcons.chevron_up,
                ),
              ),
              CupertinoButton(
                onPressed: () => share(context, widget.file),
                child: const Icon(CupertinoIcons.share),
              ),
            ],
          ),
          if (samples != null) ...[
            Wrap(
              children: [
                for (int i = 0; i < sensor.labels.length; i++)
                  CupertinoButton(
                    onPressed: () => setState(() => axis = i),
                    child: Text(
                      sensor.labels[i],
                      style: style(14, color: i == axis ? accent : muted),
                    ),
                  ),
              ],
            ),
            Text(
              '${samples.length} samples · ${sensor.unit(axis)}',
              style: style(13, color: muted),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              height: 160,
              child: CustomPaint(
                painter: Trend(
                  samples,
                  axis,
                  max(
                    1,
                    (samples.last.time
                                .difference(samples.first.time)
                                .inMilliseconds /
                            1000)
                        .ceil(),
                  ),
                  sensor.digits(axis),
                  archived: true,
                ),
              ),
            ),
          ],
          CupertinoButton(
            padding: EdgeInsets.zero,
            onPressed: () async {
              final yes = await showCupertinoDialog<bool>(
                context: context,
                builder: (ctx) => CupertinoAlertDialog(
                  title: const Text('Delete this recording?'),
                  actions: [
                    CupertinoDialogAction(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('Cancel'),
                    ),
                    CupertinoDialogAction(
                      isDestructiveAction: true,
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('Delete'),
                    ),
                  ],
                ),
              );
              if (yes == true) {
                try {
                  await widget.file.delete();
                  if (mounted) setState(() => deleted = true);
                } catch (_) {
                  if (context.mounted) {
                    await message(context, 'Could not delete file.');
                  }
                }
              }
            },
            child: Text(
              'Delete recording',
              style: style(13, color: CupertinoColors.systemRed),
            ),
          ),
        ],
      ),
    );
  }
}

import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart'
    show
        DefaultMaterialLocalizations,
        Scaffold,
        ScaffoldState,
        Drawer,
        Theme,
        ThemeData;
import 'archive.dart';
import 'plots.dart';
import 'sensors.dart';

void main() => runApp(const Atlas());

class Atlas extends StatelessWidget {
  const Atlas({super.key});
  @override
  Widget build(BuildContext context) => CupertinoApp(
    localizationsDelegates: const [DefaultMaterialLocalizations.delegate],
    debugShowCheckedModeBanner: false,
    title: 'Sensor Atlas',
    theme: const CupertinoThemeData(
      brightness: Brightness.dark,
      primaryColor: accent,
      scaffoldBackgroundColor: bg,
      barBackgroundColor: bg,
    ),
    home: Theme(data: ThemeData.dark(), child: const Dashboard()),
  );
}

class Dashboard extends StatefulWidget {
  const Dashboard({super.key});
  @override
  State<Dashboard> createState() => _DashboardState();
}

class _DashboardState extends State<Dashboard> with WidgetsBindingObserver {
  final scaffold = GlobalKey<ScaffoldState>();
  Instrument sensor = Instrument.pressure;
  bool demo = true, busy = false;
  int axis = 0, seconds = 30, generation = 0, count = 0;
  StreamSubscription<List<double>>? subscription;
  Timer? timer, timeout;
  String? error;
  final history = <Sample>[];
  IOSink? sink;
  File? file;
  bool get locked => busy || sink != null;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    start();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    clear();
    sink?.close();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      if (sink != null) finish();
      clear();
    } else if (state == AppLifecycleState.resumed &&
        timer == null &&
        subscription == null) {
      setState(start);
    }
  }

  void clear() {
    generation++;
    subscription?.cancel();
    subscription = null;
    timer?.cancel();
    timer = null;
    timeout?.cancel();
    history.clear();
    error = null;
  }

  void start() {
    clear();
    final token = generation;
    if (demo) {
      final now = DateTime.now();
      final watch = Stopwatch()..start();
      for (int i = 600; i >= 0; i--) {
        history.add(
          Sample(now.subtract(interval * i), sensor.simulate(-i / 10)),
        );
      }
      timer = Timer.periodic(
        interval,
        (_) => receive(sensor.simulate(watch.elapsedMilliseconds / 1000)),
      );
    } else {
      timeout = Timer(Duration(seconds: sensor == Instrument.gps ? 20 : 5), () {
        if (history.isEmpty && error == null) {
          setState(
            () => error =
                'No data yet. Check sensor availability or try simulation.',
          );
        }
      });
      void fail(Object e) {
        if (mounted && generation == token) {
          if (sink != null) finish();
          setState(() {
            error = e is StateError
                ? e.message
                : 'Sensor unavailable. Try simulation or another device.';
            history.clear();
          });
        }
      }

      try {
        subscription = device(sensor).listen(
          (v) {
            if (token == generation) receive(v);
          },
          onError: fail,
          cancelOnError: true,
        );
      } catch (e) {
        fail(e);
      }
    }
  }

  void receive(List<double> values) {
    if (!mounted || values.any((v) => !v.isFinite)) return;
    final now = DateTime.now();
    final sample = Sample(now, values);
    if (sink != null) {
      sink!.write('${sample.csv(sensor, demo)}\r\n');
      count++;
    }
    setState(() {
      error = null;
      history.add(sample);
      while (history.length > 1 &&
          now.difference(history.first.time) > const Duration(minutes: 5)) {
        history.removeAt(0);
      }
    });
  }

  Future<void> record() async {
    setState(() => busy = true);
    try {
      final f = await newFile(sensor, demo);
      if (!mounted) return;
      file = f;
      final output = f.openWrite(mode: FileMode.append);
      output.done.catchError((Object e) {
        if (mounted && sink == output) {
          setState(() => sink = null);
          message(context, 'Recording interrupted. Check available storage.');
        }
      });
      sink = output;
      count = 0;
      if (history.isNotEmpty) {
        output.write('${history.last.csv(sensor, demo)}\r\n');
        count++;
      }
    } catch (_) {
      if (mounted) message(context, 'Cannot start recording. Check storage.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> finish() async {
    final output = sink!;
    setState(() {
      sink = null;
      busy = true;
    });
    try {
      await output.flush();
      await output.close();
    } catch (_) {
      if (mounted) message(context, 'Could not save all readings.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> export() async {
    if (history.isEmpty) return;
    setState(() => busy = true);
    try {
      final selected = sensor;
      final rows = visible.map((s) => s.csv(selected, demo)).join('\r\n');
      final f = await newFile(selected, demo);
      await f.writeAsString('$rows\r\n', mode: FileMode.append);
      if (mounted) await share(context, f);
    } catch (_) {
      if (mounted) message(context, 'Could not export readings.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  List<Sample> get visible => history
      .where(
        (s) =>
            history.last.time.difference(s.time) <= Duration(seconds: seconds),
      )
      .toList();
  Future<void> archive() async {
    scaffold.currentState!.closeDrawer();
    await Navigator.of(
      context,
    ).push(CupertinoPageRoute(builder: (_) => const Archive()));
    final previous = file;
    if (previous != null &&
        !await previous.exists() &&
        mounted &&
        file == previous) {
      setState(() => file = null);
    }
  }

  Widget drawer() => Drawer(
    width: MediaQuery.sizeOf(context).width * .86,
    backgroundColor: bg,
    child: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          Row(
            children: [
              const Icon(CupertinoIcons.waveform, color: accent, size: 30),
              const SizedBox(width: 10),
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Sensor Atlas',
                    style: style(24, weight: FontWeight.bold),
                  ),
                ),
              ),
              CupertinoButton(
                onPressed: () => scaffold.currentState!.closeDrawer(),
                child: const Icon(CupertinoIcons.xmark, color: muted),
              ),
            ],
          ),
          const SizedBox(height: 30),
          Text('DATA SOURCE', style: style(12, color: muted)),
          const SizedBox(height: 12),
          CupertinoSlidingSegmentedControl<bool>(
            groupValue: demo,
            children: const {true: Text('Simulation'), false: Text('Device')},
            onValueChanged: (v) {
              if (v != null && v != demo) {
                setState(() {
                  demo = v;
                  start();
                });
              }
            },
          ),
          const SizedBox(height: 28),
          Text('SENSORS', style: style(12, color: muted)),
          const SizedBox(height: 10),
          for (final s in Instrument.values)
            CupertinoButton(
              color: s == sensor ? accent.withValues(alpha: .12) : bg,
              padding: const EdgeInsets.all(15),
              onPressed: () {
                scaffold.currentState!.closeDrawer();
                if (s != sensor) {
                  setState(() {
                    sensor = s;
                    axis = 0;
                    start();
                  });
                }
              },
              child: Row(
                children: [
                  Icon(s.icon, color: s == sensor ? accent : muted),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Text(
                      s.title,
                      style: style(
                        17,
                        color: s == sensor ? accent : CupertinoColors.white,
                      ),
                    ),
                  ),
                  if (s == sensor)
                    const Icon(CupertinoIcons.check_mark, color: accent),
                ],
              ),
            ),
          const SizedBox(height: 18),
          CupertinoButton(
            color: panel,
            onPressed: archive,
            child: const Row(
              children: [
                Icon(CupertinoIcons.folder, color: accent),
                SizedBox(width: 14),
                Text(
                  'Recordings',
                  style: TextStyle(color: CupertinoColors.white),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );

  Widget readout() {
    final values = history.last.values;
    if (sensor == Instrument.pressure) {
      return Center(
        child: SizedBox(
          width: 280,
          height: 225,
          child: CustomPaint(
            painter: Dial(values.first),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const SizedBox(height: 23),
                const Icon(CupertinoIcons.wind, color: accent, size: 25),
                const SizedBox(height: 6),
                Text(
                  values.first.toStringAsFixed(2),
                  style: style(44, weight: FontWeight.w600),
                ),
                Text('hPa', style: style(17, color: accent)),
              ],
            ),
          ),
        ),
      );
    }
    final gps = sensor == Instrument.gps;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (int i = 0; i < values.length; i++)
          SizedBox(
            width:
                (min(MediaQuery.sizeOf(context).width, 600.0) -
                    40 -
                    (gps ? 8 : 16)) /
                (gps ? 2 : 3),
            child: CupertinoButton(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 12),
              color: i == axis ? colors[i % 3].withValues(alpha: .16) : panel,
              onPressed: () => setState(() => axis = i),
              child: Column(
                children: [
                  Text(
                    sensor.labels[i],
                    style: style(14, color: colors[i % 3]),
                  ),
                  const SizedBox(height: 7),
                  FittedBox(
                    child: Text(
                      values[i].toStringAsFixed(sensor.digits(i)),
                      style: style(23, weight: FontWeight.w600),
                    ),
                  ),
                  Text(sensor.unit(i), style: style(13, color: muted)),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget graph() {
    final samples = visible;
    final vals = samples.map((s) => s.values[axis]);
    Widget stat(String title, double v) => Expanded(
      child: Column(
        children: [
          Text(title, style: style(12, color: muted)),
          const SizedBox(height: 5),
          FittedBox(
            child: Text(
              v.toStringAsFixed(sensor.digits(axis)),
              style: style(16),
            ),
          ),
        ],
      ),
    );
    return Container(
      decoration: BoxDecoration(
        color: panel,
        borderRadius: BorderRadius.circular(22),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${sensor.labels[axis]} · ${sensor.unit(axis)}',
                  style: style(15, weight: FontWeight.w600),
                ),
              ),
              CupertinoSlidingSegmentedControl<int>(
                groupValue: seconds,
                children: {
                  for (final n in [10, 30, 60, 300])
                    n: Text(
                      n >= 60 ? '${n ~/ 60}m' : '${n}s',
                      style: style(12),
                    ),
                },
                onValueChanged: (v) => setState(() => seconds = v ?? seconds),
              ),
            ],
          ),
          const SizedBox(height: 18),
          SizedBox(
            width: double.infinity,
            height: 148,
            child: CustomPaint(
              painter: Trend(samples, axis, seconds, sensor.digits(axis)),
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              stat('Min', vals.reduce(min)),
              stat('Average', vals.reduce((a, b) => a + b) / vals.length),
              stat('Max', vals.reduce(max)),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    key: scaffold,
    backgroundColor: bg,
    drawer: locked ? null : drawer(),
    body: CupertinoTheme(
      data: const CupertinoThemeData(
        brightness: Brightness.dark,
        primaryColor: accent,
      ),
      child: DefaultTextStyle(
        style: style(16),
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 600),
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Row(
                      children: [
                        CupertinoButton(
                          onPressed: locked
                              ? null
                              : () => scaffold.currentState!.openDrawer(),
                          child: const Icon(CupertinoIcons.bars, size: 27),
                        ),
                        Expanded(
                          child: Center(
                            child: CupertinoButton(
                              padding: EdgeInsets.zero,
                              onPressed: locked
                                  ? null
                                  : () => scaffold.currentState!.openDrawer(),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    CupertinoIcons.circle_fill,
                                    size: 8,
                                    color: demo ? colors[2] : accent,
                                  ),
                                  const SizedBox(width: 7),
                                  Text(
                                    demo ? 'Simulation' : 'Device',
                                    style: style(
                                      14,
                                      color: demo ? colors[2] : accent,
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  const Icon(
                                    CupertinoIcons.chevron_down,
                                    size: 13,
                                    color: muted,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        CupertinoButton(
                          onPressed: locked ? null : archive,
                          child: const Icon(CupertinoIcons.folder),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: ListView(
                      key: ValueKey(sensor),
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                sensor.title,
                                style: style(32, weight: FontWeight.bold),
                              ),
                            ),
                            CupertinoButton(
                              padding: EdgeInsets.zero,
                              onPressed: () => message(context, sensor.help),
                              child: const Icon(
                                CupertinoIcons.info_circle,
                                color: muted,
                                size: 22,
                              ),
                            ),
                          ],
                        ),
                        Text(sensor.subtitle, style: style(15, color: muted)),
                        const SizedBox(height: 16),
                        if (history.isNotEmpty) ...[
                          readout(),
                          const SizedBox(height: 16),
                          graph(),
                          if (sensor != Instrument.pressure)
                            Padding(
                              padding: const EdgeInsets.only(top: 14),
                              child: Text(
                                'Tap a reading to plot it.',
                                textAlign: TextAlign.center,
                                style: style(13, color: muted),
                              ),
                            ),
                        ] else
                          Padding(
                            padding: const EdgeInsets.only(top: 75),
                            child: Column(
                              children: [
                                if (error == null)
                                  const CupertinoActivityIndicator()
                                else
                                  Icon(sensor.icon, size: 45, color: muted),
                                const SizedBox(height: 20),
                                Text(
                                  error ?? 'Waiting for readings…',
                                  textAlign: TextAlign.center,
                                ),
                                if (error != null) ...[
                                  CupertinoButton(
                                    onPressed: () => setState(start),
                                    child: const Text('Retry'),
                                  ),
                                  CupertinoButton(
                                    onPressed: () => setState(() {
                                      demo = true;
                                      start();
                                    }),
                                    child: const Text('Use simulation'),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        const SizedBox(height: 16),
                      ],
                    ),
                  ),
                  if (file != null && !locked)
                    CupertinoButton(
                      padding: EdgeInsets.zero,
                      onPressed: () => share(context, file!),
                      child: Text(
                        'Share last recording · $count samples',
                        style: style(14, color: accent),
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 14),
                    child: Row(
                      children: [
                        Expanded(
                          child: CupertinoButton(
                            color: accent,
                            onPressed: busy || history.isEmpty
                                ? null
                                : sink == null
                                ? record
                                : finish,
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  sink == null
                                      ? CupertinoIcons.circle_filled
                                      : CupertinoIcons.stop_fill,
                                  color: sink == null
                                      ? bg
                                      : CupertinoColors.systemRed,
                                  size: 16,
                                ),
                                const SizedBox(width: 8),
                                Flexible(
                                  child: FittedBox(
                                    child: Text(
                                      sink == null ? 'Record' : 'Stop · $count',
                                      style: style(
                                        17,
                                        color: bg,
                                        weight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        CupertinoButton(
                          color: panel,
                          onPressed: locked || history.isEmpty ? null : export,
                          child: Row(
                            children: [
                              const Icon(
                                CupertinoIcons.share,
                                size: 19,
                                color: accent,
                              ),
                              const SizedBox(width: 8),
                              Text('CSV', style: style(16, color: accent)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

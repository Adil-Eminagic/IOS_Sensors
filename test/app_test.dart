import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sensor_atlas/main.dart';
import 'package:sensor_atlas/sensors.dart';
import 'package:sensor_atlas/plots.dart';

void main() {
  test('CSV metadata and units match every channel', () {
    for (final s in Instrument.values) {
      final sample = Sample(DateTime.utc(2026), s.simulate(0));
      expect(sample.values.length, s.labels.length);
      expect(sample.csv(s, true).split(',').length, s.header.split(',').length);
      expect(sample.csv(s, false), contains('Z,device,'));
      expect(sample.csv(s, true), contains('Z,simulation,'));
    }
  });
  testWidgets('narrow phone, drawer, all sensors and selectable traces', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const Atlas());
    expect(find.text('Barometer'), findsOneWidget);
    expect(find.text('Simulation'), findsOneWidget);
    await tester.tap(find.text('10s'));
    await tester.pump(const Duration(milliseconds: 500));
    Trend trend() => tester
        .widgetList<CustomPaint>(find.byType(CustomPaint))
        .map((w) => w.painter)
        .whereType<Trend>()
        .single;
    expect(trend().seconds, 10);
    for (final s in Instrument.values.skip(1)) {
      await tester.tap(find.byIcon(CupertinoIcons.bars));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump();
      await tester.tap(find.text(s.title).last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump();
      expect(find.text(s.title), findsOneWidget);
      await tester.tap(find.text(s.labels.last).first);
      await tester.pump();
      expect(trend().index, s.labels.length - 1);
    }
    await tester.pumpWidget(const SizedBox());
  });
}

import 'dart:async';
import 'dart:math';
import 'package:flutter/cupertino.dart';
import 'package:geolocator/geolocator.dart';
import 'package:sensors_plus/sensors_plus.dart';

enum Instrument {
  pressure(
    'Barometer',
    CupertinoIcons.gauge,
    'Air pressure',
    ['Pressure'],
    ['hPa'],
    'Pressure usually falls as you climb. Compare readings on two floors of a building. Weather also affects pressure.',
  ),
  accel(
    'Accelerometer',
    CupertinoIcons.move,
    'Acceleration including gravity',
    ['X', 'Y', 'Z'],
    ['m/s²'],
    'Hold the phone still and tilt it. Gravity shifts between the three device axes.',
  ),
  gyro(
    'Gyroscope',
    CupertinoIcons.rotate_right,
    'Angular velocity',
    ['X', 'Y', 'Z'],
    ['rad/s'],
    'Turn the phone around one axis. The sign indicates direction and the reading returns toward zero when rotation stops.',
  ),
  imu(
    'IMU',
    CupertinoIcons.cube,
    'Acceleration & rotation',
    ['Ax', 'Ay', 'Az', 'Gx', 'Gy', 'Gz'],
    ['m/s²', 'm/s²', 'm/s²', 'rad/s', 'rad/s', 'rad/s'],
    'A is acceleration including gravity. G is angular velocity. Each accelerometer update is paired with the latest gyroscope reading, without hardware synchronization or sensor fusion.',
  ),
  magnetic(
    'Magnetometer',
    CupertinoIcons.compass,
    'Magnetic field',
    ['X', 'Y', 'Z'],
    ['µT'],
    'Rotate the phone slowly. The field components change with orientation. Nearby metal can distort the readings.',
  ),
  gps(
    'GPS',
    CupertinoIcons.location_fill,
    'Device location',
    ['Altitude', 'Speed', 'Latitude', 'Longitude', 'Accuracy'],
    ['m', 'm/s', '°', '°', 'm'],
    'Location comes from the system location service. Accuracy is the estimated horizontal uncertainty. Satellite reception can be poor indoors. Negative speed means unavailable.',
  );

  const Instrument(
    this.title,
    this.icon,
    this.subtitle,
    this.labels,
    this.units,
    this.help,
  );
  final String title, subtitle, help;
  final IconData icon;
  final List<String> labels, units;
  String unit(int i) => units.length == 1 ? units.first : units[i];
  int digits(int i) => unit(i) == '°' ? 6 : 2;
  String get header =>
      'timestamp_utc,source,sensor,${[for (int i = 0; i < labels.length; i++) '${labels[i]} (${unit(i)})'].join(",")}';
  List<double> simulate(double t) {
    final a = [.6 * sin(t), .9 * cos(t * .8), 9.81 + .25 * sin(t * 3)];
    final g = [.5 * sin(t * 2), .24 * cos(t), .7 * sin(.7 * t)];
    return switch (this) {
      pressure => [
        1013.25 + 1.4 * sin(t * .16) + .46 * cos(t * .47) + .11 * sin(t * 2),
      ],
      accel => a,
      gyro => g,
      imu => [...a, ...g],
      magnetic => [21 + 5 * sin(t), -7 + 3 * cos(t), 41 + 2 * sin(t * .4)],
      gps => [
        518 + 6 * sin(t * .09),
        2.3 + .3 * sin(t),
        43.8563 + .00035 * sin(t * .06),
        18.4131 + .0005 * cos(t * .06),
        4 + sin(t * .3),
      ],
    };
  }
}

class Sample {
  Sample(this.time, this.values);
  final DateTime time;
  final List<double> values;
  String csv(Instrument sensor, bool demo) =>
      '${time.toUtc().toIso8601String()},${demo ? "simulation" : "device"},${sensor.name},${values.join(",")}';
}

const interval = Duration(milliseconds: 100);
Stream<List<double>> device(Instrument sensor) {
  late final acceleration = accelerometerEventStream(
    samplingPeriod: interval,
  ).map((e) => [e.x, e.y, e.z]);
  late final rotation = gyroscopeEventStream(
    samplingPeriod: interval,
  ).map((e) => [e.x, e.y, e.z]);
  return switch (sensor) {
    Instrument.pressure => barometerEventStream(
      samplingPeriod: interval,
    ).map((e) => [e.pressure]),
    Instrument.accel => acceleration,
    Instrument.gyro => rotation,
    Instrument.magnetic => magnetometerEventStream(
      samplingPeriod: interval,
    ).map((e) => [e.x, e.y, e.z]),
    Instrument.gps => location(),
    Instrument.imu => Stream.multi((c) {
      List<double>? latest;
      final gyro = rotation.listen((v) => latest = v, onError: c.addError);
      final accel = acceleration.listen((v) {
        if (latest != null) c.add([...v, ...latest!]);
      }, onError: c.addError);
      c.onCancel = () async {
        await Future.wait([gyro.cancel(), accel.cancel()]);
      };
    }),
  };
}

Stream<List<double>> location() async* {
  if (!await Geolocator.isLocationServiceEnabled()) {
    throw StateError('Enable location services and retry.');
  }
  var permission = await Geolocator.checkPermission();
  if (permission == LocationPermission.denied) {
    permission = await Geolocator.requestPermission();
  }
  if (permission != LocationPermission.always &&
      permission != LocationPermission.whileInUse) {
    throw StateError('Allow location access in Settings and retry.');
  }
  await for (final p in Geolocator.getPositionStream(
    locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
  )) {
    yield [p.altitude, p.speed, p.latitude, p.longitude, p.accuracy];
  }
}

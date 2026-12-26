# asteroid_ephemeris_lite

[简体中文](https://github.com/RedSC1/dart-asteroid-ephemeris-lite/blob/main/README.md) | [English](https://github.com/RedSC1/dart-asteroid-ephemeris-lite/blob/main/README.en.md)

A lightweight asteroid ephemeris package for Dart and Flutter. It provides heliocentric and geocentric geometric positions for nine minor bodies in fixed mean-J2000 ecliptic axes. Results are three-dimensional vectors in AU. The implementation is pure Dart and supports Dart VM and Dart Web.

This package is ported from [`asteroid-ephemeris-lite`](https://www.npmjs.com/package/asteroid-ephemeris-lite). It uses [`ephemeris_lite`](https://pub.dev/packages/ephemeris_lite) for coordinate conversion and Earth positions. Asteroid coefficients are distributed separately so applications that only need the astronomy and calendar core do not download them.

**1.4.0** — Use named functions for individual bodies. Geocentric positions use the matching Earth model.

## Installation

```yaml
dependencies:
  ephemeris_lite: ^1.4.0
  asteroid_ephemeris_lite: ^1.4.0
```

Run `dart pub get`, or `flutter pub get` in a Flutter project.

## Usage

```dart
import 'package:asteroid_ephemeris_lite/asteroid_ephemeris_lite.dart';
import 'package:ephemeris_lite/ephemeris_lite.dart';

void main() {
  const jdTT = 2451545.0;
  final ceresFromSun = asteroidHeliocentricPosition(Asteroid.ceres, jdTT);
  final chironFromEarth = asteroidGeocentricPosition(
    Asteroid.chiron,
    jdTT,
    accuracy: Accuracy.accurate,
  );
  print(ceresFromSun);
  print(chironFromEarth);
}
```

The complete runnable source is available in [`example/main.dart`](https://github.com/RedSC1/dart-asteroid-ephemeris-lite/blob/main/example/main.dart).

Supported bodies are Ceres, Pallas, Juno, Vesta, Eros, asteroid 1181 Lilith, Chiron, Pholus, and Nessus. `Asteroid.lilith1181` means asteroid 1181 and is unrelated to the lunar-apogee point sometimes called Black Moon Lilith.

## Time and coordinates

- Input is a finite Julian day on the TT time scale. The supported interval is astronomical years -3000 through 3000.
- Output is an AU vector in fixed mean-J2000 ecliptic and equinox axes.
- The heliocentric function is Sun-centered. The geocentric function subtracts the Earth model selected by `accuracy`.
- `accuracy` changes only the Earth model used for geocentric subtraction, not the asteroid model.
- Results are geometric positions without light time, aberration, gravitational deflection, precession-nutation, or topocentric parallax.
- Offline source samples use TDB. The millisecond-scale periodic TT-TDB difference is far below this compact model's error budget.

## Models and accuracy

Six moderate-eccentricity bodies use segmented Poisson fits of osculating elements. Three centaurs use adaptive Cartesian Chebyshev fits. A quintic correction near each segment boundary keeps positions continuous. The public API does not provide asteroid velocities and makes no analytic velocity claim.

For a fixed selection use the named helpers, e.g. `ceresHeliocentricPosition(jdTT)` or `chironGeocentricPosition(jdTT, accuracy: Accuracy.mid)`. Replace the prefix with any `Asteroid` enum name. This allows the compiler to drop unrelated tables. Dynamic calls retain the generic API; each body is decoded only on first use.

The first six bodies use element-specific quantization with finer secular terms; the centaurs use a 32 km coordinate coefficient step. This step is not a bound on position error. Segment boundaries and frequencies are unchanged.

The following JS reference results for the same quantized heliocentric tables (1,207,800 samples across all nine bodies, including additional points near boundaries and in shorter JPL intervals; official and extended references described below) are observations, not strict all-time bounds. `asteroidModelInfo.positionErrorBudgetKm` publishes the more conservative regression limits.

| Body | 3D position RMS | Maximum 3D position | Maximum direction error |
| --- | ---: | ---: | ---: |
| Ceres | 14,772 km | 59,372 km | 32.090″ |
| Pallas | 25,481 km | 164,307 km | 129.428″ |
| Juno | 46,987 km | 252,740 km | 172.564″ |
| Vesta | 13,321 km | 40,466 km | 24.223″ |
| Eros | 20,578 km | 102,249 km | 123.671″ |
| 1181 Lilith | 7,380 km | 45,166 km | 27.886″ |
| Chiron | 613 km | 4,496 km | 0.520″ |
| Pholus | 612 km | 5,039 km | 0.592″ |
| Nessus | 537 km | 1,370 km | 0.108″ |

These models suit approximate positions, visualization, and candidate-event screening in size-constrained applications. Use a suitable JPL SPK or another validated numerical ephemeris for astrometry, occultation prediction, spacecraft navigation, or work requiring kilometre-level guarantees.

## Data provenance and long-range limits

- Ceres, Pallas, Juno, and Vesta use JPL `sb441-n16` samples throughout the published interval.
- Eros uses JPL `sb441-n373s` approximately from 1550 to 2650; dates outside that interval use continuous project-generated numerical integrations.
- Asteroid 1181 Lilith, Chiron, Pholus, and Nessus use JPL Horizons SPKs approximately from 1799 to 2101; dates outside that interval use extensions from the same offline data project.

Results outside the stated official SPK intervals must not be described as direct JPL ephemerides. Long-range uncertainty also grows through initial-orbit uncertainty, dynamical-model limits, and chaotic amplification during close encounters.

## License and attribution

[MPL-2.0](https://github.com/RedSC1/dart-asteroid-ephemeris-lite/blob/main/LICENSE) · [Third-party notices](https://github.com/RedSC1/dart-asteroid-ephemeris-lite/blob/main/THIRD_PARTY_NOTICES.md) · [中文第三方声明](https://github.com/RedSC1/dart-asteroid-ephemeris-lite/blob/main/THIRD_PARTY_NOTICES.zh-CN.md)

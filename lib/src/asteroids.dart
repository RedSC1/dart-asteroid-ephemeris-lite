import 'dart:math' as math;
import 'dart:typed_data';

import 'package:ephemeris_lite/ephemeris_lite.dart';

import 'asteroid_kepler.dart';
import 'generated/asteroid_data.dart';

const _j2000 = 2451545.0;
const _julianYearDays = 365.25;
const _startYear = -3000.0;
const _endYear = 3000.0;
const _segmentYears = 600.0;
const _segmentsPerBody = 10;
const _stableBlendYears = 5.0;
const _frequencyCount = 64;
const _elementCount = 6;
const _secularCount = 6;
const _amplitudeDegree = 2;
const _coefficientRows = 390;
const _segmentBytes =
    16 + _frequencyCount * 4 + _coefficientRows * _elementCount * 4;
const _centaurStartJd = 625295.0;
const _centaurTickDays = 0.125 * _julianYearDays;
const _centaurTickCount = 48000;
const _centaurRecordBytes = 98;
const _centaurBlendFraction = 0.2;

/// A minor body supported by the lightweight model.
enum Asteroid {
  ceres('ceres'),
  pallas('pallas'),
  juno('juno'),
  vesta('vesta'),
  eros('eros'),
  lilith1181('lilith_1181'),
  chiron('chiron'),
  pholus('pholus'),
  nessus('nessus');

  const Asteroid(this.id);

  /// Stable identifier shared with the JavaScript package and data fixtures.
  final String id;
}

/// Descriptive metadata and conservative regression limits for the model.
final class AsteroidModelInfo {
  const AsteroidModelInfo({
    required this.bodies,
    required this.intervalYears,
    required this.frame,
    required this.center,
    required this.unit,
    required this.model,
    required this.continuity,
    required this.positionErrorBudgetKm,
  });

  final List<Asteroid> bodies;
  final List<int> intervalYears;
  final String frame;
  final String center;
  final String unit;
  final String model;
  final String continuity;
  final Map<Asteroid, double> positionErrorBudgetKm;
}

/// Metadata describing the published asteroid model.
final asteroidModelInfo = AsteroidModelInfo(
  bodies: List<Asteroid>.unmodifiable(Asteroid.values),
  intervalYears: List<int>.unmodifiable(const [-3000, 3000]),
  frame: 'J2000 mean/dynamical ecliptic and equinox',
  center: 'Sun',
  unit: 'AU',
  model: 'segmented Poisson elements and adaptive Cartesian Chebyshev fits',
  continuity: 'quintic boundary correction',
  positionErrorBudgetKm: Map<Asteroid, double>.unmodifiable(const {
    Asteroid.ceres: 100000.0,
    Asteroid.pallas: 450000.0,
    Asteroid.juno: 600000.0,
    Asteroid.vesta: 75000.0,
    Asteroid.eros: 200000.0,
    Asteroid.lilith1181: 100000.0,
    Asteroid.chiron: 10000.0,
    Asteroid.pholus: 10000.0,
    Asteroid.nessus: 10000.0,
  }),
);

double _checkedYear(double jdTT) {
  if (!jdTT.isFinite) {
    throw ArgumentError.value(jdTT, 'jdTT', 'must be finite');
  }
  final year = 2000 + (jdTT - _j2000) / _julianYearDays;
  if (year < _startYear || year > _endYear) {
    throw RangeError(
      'asteroid model supports astronomical years '
      '${_startYear.toInt()} through ${_endYear.toInt()}',
    );
  }
  return year;
}

double _coefficient(ByteData view, int base, int row, int element) {
  final offset =
      base + 16 + _frequencyCount * 4 + (row * _elementCount + element) * 4;
  return view.getFloat32(offset, Endian.little);
}

List<double> _evaluateSegmentElements(
  ByteData data,
  int segmentIndex,
  double jdTT,
) {
  final base = segmentIndex * _segmentBytes;
  final epoch = data.getFloat64(base, Endian.little);
  final halfSpan = data.getFloat64(base + 8, Endian.little);
  final normalized = (jdTT - epoch) / halfSpan;
  final years = (jdTT - epoch) / _julianYearDays;
  final elements = List<double>.filled(_elementCount, 0);

  var power = 1.0;
  for (var row = 0; row < _secularCount; row++) {
    for (var element = 0; element < _elementCount; element++) {
      elements[element] += power * _coefficient(data, base, row, element);
    }
    power *= normalized;
  }

  var envelope = 1.0;
  for (var degree = 0; degree <= _amplitudeDegree; degree++) {
    final cosineRow = _secularCount + degree * 2 * _frequencyCount;
    final sineRow = cosineRow + _frequencyCount;
    for (
      var frequencyIndex = 0;
      frequencyIndex < _frequencyCount;
      frequencyIndex++
    ) {
      final frequency = data.getFloat32(
        base + 16 + frequencyIndex * 4,
        Endian.little,
      );
      final phase = 2 * math.pi * years * frequency;
      final cosine = math.cos(phase);
      final sine = math.sin(phase);
      for (var element = 0; element < _elementCount; element++) {
        elements[element] +=
            envelope *
            (_coefficient(data, base, cosineRow + frequencyIndex, element) *
                    cosine +
                _coefficient(data, base, sineRow + frequencyIndex, element) *
                    sine);
      }
    }
    envelope *= normalized;
  }
  return elements;
}

double _smootherstep(double value) {
  final x = value.clamp(0.0, 1.0);
  return x * x * x * (x * (x * 6 - 15) + 10);
}

List<double> _correctedBoundaryPosition(
  List<double> raw,
  List<double> ownAtBoundary,
  List<double> otherAtBoundary,
  double distance,
  double width,
) {
  final weight = 1 - _smootherstep(distance / width);
  return List<double>.generate(
    3,
    (index) =>
        raw[index] +
        weight * (otherAtBoundary[index] - ownAtBoundary[index]) / 2,
    growable: false,
  );
}

List<double> _stableIcrfPosition(ByteData data, double jdTT, double year) {
  final segmentIndex = ((year - _startYear) / _segmentYears).floor().clamp(
    0,
    _segmentsPerBody - 1,
  );
  final raw = _elementsToPosition(
    _evaluateSegmentElements(data, segmentIndex, jdTT),
  );
  final segmentStartYear = _startYear + segmentIndex * _segmentYears;
  final distanceFromStart = year - segmentStartYear;
  if (segmentIndex > 0 && distanceFromStart < _stableBlendYears) {
    final boundaryJd = _j2000 + (segmentStartYear - 2000) * _julianYearDays;
    final own = _elementsToPosition(
      _evaluateSegmentElements(data, segmentIndex, boundaryJd),
    );
    final other = _elementsToPosition(
      _evaluateSegmentElements(data, segmentIndex - 1, boundaryJd),
    );
    return _correctedBoundaryPosition(
      raw,
      own,
      other,
      distanceFromStart,
      _stableBlendYears,
    );
  }
  final distanceFromEnd = segmentStartYear + _segmentYears - year;
  if (segmentIndex + 1 < _segmentsPerBody &&
      distanceFromEnd < _stableBlendYears) {
    final boundaryJd =
        _j2000 + (segmentStartYear + _segmentYears - 2000) * _julianYearDays;
    final own = _elementsToPosition(
      _evaluateSegmentElements(data, segmentIndex, boundaryJd),
    );
    final other = _elementsToPosition(
      _evaluateSegmentElements(data, segmentIndex + 1, boundaryJd),
    );
    return _correctedBoundaryPosition(
      raw,
      own,
      other,
      distanceFromEnd,
      _stableBlendYears,
    );
  }
  return raw;
}

List<double> _elementsToPosition(List<double> elements) {
  final semiMajorAxis = elements[0];
  final eccentricity = elements[1];
  final inclination = elements[2];
  final ascendingNode = elements[3];
  final periapsis = elements[4];
  final meanAnomaly = elements[5];
  final trueAnomaly = asteroidTrueAnomaly(meanAnomaly, eccentricity);
  final radius = asteroidOrbitalRadius(
    semiMajorAxis,
    eccentricity,
    trueAnomaly,
  );
  final xOrbit = radius * math.cos(trueAnomaly);
  final yOrbit = radius * math.sin(trueAnomaly);
  final cosineNode = math.cos(ascendingNode);
  final sineNode = math.sin(ascendingNode);
  final cosineInclination = math.cos(inclination);
  final sineInclination = math.sin(inclination);
  final cosinePeriapsis = math.cos(periapsis);
  final sinePeriapsis = math.sin(periapsis);
  return [
    (cosineNode * cosinePeriapsis -
                sineNode * sinePeriapsis * cosineInclination) *
            xOrbit +
        (-cosineNode * sinePeriapsis -
                sineNode * cosinePeriapsis * cosineInclination) *
            yOrbit,
    (sineNode * cosinePeriapsis +
                cosineNode * sinePeriapsis * cosineInclination) *
            xOrbit +
        (-sineNode * sinePeriapsis +
                cosineNode * cosinePeriapsis * cosineInclination) *
            yOrbit,
    sinePeriapsis * sineInclination * xOrbit +
        cosinePeriapsis * sineInclination * yOrbit,
  ];
}

({int index, int offset, int startTick, int endTick}) _centaurRecord(
  ByteData data,
  int index,
) {
  final count = data.lengthInBytes ~/ _centaurRecordBytes;
  final offset = index * _centaurRecordBytes;
  final startTick = data.getUint16(offset, Endian.little);
  final endTick = index + 1 < count
      ? data.getUint16(offset + _centaurRecordBytes, Endian.little)
      : _centaurTickCount;
  return (index: index, offset: offset, startTick: startTick, endTick: endTick);
}

({int index, int offset, int startTick, int endTick}) _findCentaurRecord(
  ByteData data,
  double jdTT,
) {
  final count = data.lengthInBytes ~/ _centaurRecordBytes;
  final targetTick = (jdTT - _centaurStartJd) / _centaurTickDays;
  var low = 0;
  var high = count;
  while (low + 1 < high) {
    final middle = (low + high) >>> 1;
    final tick = data.getUint16(middle * _centaurRecordBytes, Endian.little);
    if (tick <= targetTick) {
      low = middle;
    } else {
      high = middle;
    }
  }
  return _centaurRecord(data, low);
}

double _centaurChebyshev(ByteData data, int offset, double x) {
  var b1 = 0.0;
  var b2 = 0.0;
  for (var degree = 7; degree >= 1; degree--) {
    final coefficient = data.getFloat32(offset + degree * 4, Endian.little);
    final b0 = 2 * x * b1 - b2 + coefficient;
    b2 = b1;
    b1 = b0;
  }
  return x * b1 - b2 + data.getFloat32(offset, Endian.little);
}

List<double> _evaluateCentaurRecord(
  ByteData data,
  ({int index, int offset, int startTick, int endTick}) record,
  double jdTT,
) {
  final start = _centaurStartJd + record.startTick * _centaurTickDays;
  final end = _centaurStartJd + record.endTick * _centaurTickDays;
  final x = (2 * jdTT - start - end) / (end - start);
  return [
    _centaurChebyshev(data, record.offset + 2, x),
    _centaurChebyshev(data, record.offset + 34, x),
    _centaurChebyshev(data, record.offset + 66, x),
  ];
}

List<double> _correctCentaurBoundary(
  ByteData data,
  ({int index, int offset, int startTick, int endTick}) record,
  List<double> raw,
  int adjacentIndex,
  int boundaryTick,
  double distance,
) {
  final adjacent = _centaurRecord(data, adjacentIndex);
  final boundaryJd = _centaurStartJd + boundaryTick * _centaurTickDays;
  final own = _evaluateCentaurRecord(data, record, boundaryJd);
  final other = _evaluateCentaurRecord(data, adjacent, boundaryJd);
  final adjacentSpan = adjacent.endTick - adjacent.startTick;
  final ownSpan = record.endTick - record.startTick;
  final width =
      math.min(ownSpan, adjacentSpan) *
      _centaurTickDays *
      _centaurBlendFraction;
  return _correctedBoundaryPosition(raw, own, other, distance, width);
}

List<double> _centaurIcrfPosition(ByteData data, double jdTT) {
  final record = _findCentaurRecord(data, jdTT);
  final raw = _evaluateCentaurRecord(data, record, jdTT);
  final count = data.lengthInBytes ~/ _centaurRecordBytes;
  final start = _centaurStartJd + record.startTick * _centaurTickDays;
  final end = _centaurStartJd + record.endTick * _centaurTickDays;
  if (record.index > 0) {
    final adjacent = _centaurRecord(data, record.index - 1);
    final width =
        math.min(
          record.endTick - record.startTick,
          adjacent.endTick - adjacent.startTick,
        ) *
        _centaurTickDays *
        _centaurBlendFraction;
    if (jdTT - start < width) {
      return _correctCentaurBoundary(
        data,
        record,
        raw,
        record.index - 1,
        record.startTick,
        jdTT - start,
      );
    }
  }
  if (record.index + 1 < count) {
    final adjacent = _centaurRecord(data, record.index + 1);
    final width =
        math.min(
          record.endTick - record.startTick,
          adjacent.endTick - adjacent.startTick,
        ) *
        _centaurTickDays *
        _centaurBlendFraction;
    if (end - jdTT < width) {
      return _correctCentaurBoundary(
        data,
        record,
        raw,
        record.index + 1,
        record.endTick,
        end - jdTT,
      );
    }
  }
  return raw;
}

List<double> _toEcliptic(List<double> icrf) =>
    List<double>.unmodifiable(icrfEquatorialToJ2000Ecliptic(icrf));

/// Geometric heliocentric ceres position (J2000 ecliptic, AU) at [jdTT].
List<double> ceresHeliocentricPosition(double jdTT) {
  final year = _checkedYear(jdTT);
  return _toEcliptic(_stableIcrfPosition(ceresData, jdTT, year));
}

/// Geometric geocentric ceres position in AU. [accuracy] selects the Earth model.
List<double> ceresGeocentricPosition(
  double jdTT, {
  Accuracy accuracy = Accuracy.accurate,
}) => _geocentric(ceresHeliocentricPosition(jdTT), jdTT, accuracy);

/// Geometric heliocentric pallas position (J2000 ecliptic, AU) at [jdTT].
List<double> pallasHeliocentricPosition(double jdTT) {
  final year = _checkedYear(jdTT);
  return _toEcliptic(_stableIcrfPosition(pallasData, jdTT, year));
}

/// Geometric geocentric pallas position in AU. [accuracy] selects the Earth model.
List<double> pallasGeocentricPosition(
  double jdTT, {
  Accuracy accuracy = Accuracy.accurate,
}) => _geocentric(pallasHeliocentricPosition(jdTT), jdTT, accuracy);

/// Geometric heliocentric juno position (J2000 ecliptic, AU) at [jdTT].
List<double> junoHeliocentricPosition(double jdTT) {
  final year = _checkedYear(jdTT);
  return _toEcliptic(_stableIcrfPosition(junoData, jdTT, year));
}

/// Geometric geocentric juno position in AU. [accuracy] selects the Earth model.
List<double> junoGeocentricPosition(
  double jdTT, {
  Accuracy accuracy = Accuracy.accurate,
}) => _geocentric(junoHeliocentricPosition(jdTT), jdTT, accuracy);

/// Geometric heliocentric vesta position (J2000 ecliptic, AU) at [jdTT].
List<double> vestaHeliocentricPosition(double jdTT) {
  final year = _checkedYear(jdTT);
  return _toEcliptic(_stableIcrfPosition(vestaData, jdTT, year));
}

/// Geometric geocentric vesta position in AU. [accuracy] selects the Earth model.
List<double> vestaGeocentricPosition(
  double jdTT, {
  Accuracy accuracy = Accuracy.accurate,
}) => _geocentric(vestaHeliocentricPosition(jdTT), jdTT, accuracy);

/// Geometric heliocentric eros position (J2000 ecliptic, AU) at [jdTT].
List<double> erosHeliocentricPosition(double jdTT) {
  final year = _checkedYear(jdTT);
  return _toEcliptic(_stableIcrfPosition(erosData, jdTT, year));
}

/// Geometric geocentric eros position in AU. [accuracy] selects the Earth model.
List<double> erosGeocentricPosition(
  double jdTT, {
  Accuracy accuracy = Accuracy.accurate,
}) => _geocentric(erosHeliocentricPosition(jdTT), jdTT, accuracy);

/// Geometric heliocentric lilith1181 position (J2000 ecliptic, AU) at [jdTT].
List<double> lilith1181HeliocentricPosition(double jdTT) {
  final year = _checkedYear(jdTT);
  return _toEcliptic(_stableIcrfPosition(lilith1181Data, jdTT, year));
}

/// Geometric geocentric lilith1181 position in AU. [accuracy] selects the Earth model.
List<double> lilith1181GeocentricPosition(
  double jdTT, {
  Accuracy accuracy = Accuracy.accurate,
}) => _geocentric(lilith1181HeliocentricPosition(jdTT), jdTT, accuracy);

/// Geometric heliocentric chiron position (J2000 ecliptic, AU) at [jdTT].
List<double> chironHeliocentricPosition(double jdTT) {
  _checkedYear(jdTT);
  return _toEcliptic(_centaurIcrfPosition(chironData, jdTT));
}

/// Geometric geocentric chiron position in AU. [accuracy] selects the Earth model.
List<double> chironGeocentricPosition(
  double jdTT, {
  Accuracy accuracy = Accuracy.accurate,
}) => _geocentric(chironHeliocentricPosition(jdTT), jdTT, accuracy);

/// Geometric heliocentric pholus position (J2000 ecliptic, AU) at [jdTT].
List<double> pholusHeliocentricPosition(double jdTT) {
  _checkedYear(jdTT);
  return _toEcliptic(_centaurIcrfPosition(pholusData, jdTT));
}

/// Geometric geocentric pholus position in AU. [accuracy] selects the Earth model.
List<double> pholusGeocentricPosition(
  double jdTT, {
  Accuracy accuracy = Accuracy.accurate,
}) => _geocentric(pholusHeliocentricPosition(jdTT), jdTT, accuracy);

/// Geometric heliocentric nessus position (J2000 ecliptic, AU) at [jdTT].
List<double> nessusHeliocentricPosition(double jdTT) {
  _checkedYear(jdTT);
  return _toEcliptic(_centaurIcrfPosition(nessusData, jdTT));
}

/// Geometric geocentric nessus position in AU. [accuracy] selects the Earth model.
List<double> nessusGeocentricPosition(
  double jdTT, {
  Accuracy accuracy = Accuracy.accurate,
}) => _geocentric(nessusHeliocentricPosition(jdTT), jdTT, accuracy);

/// Returns the geometric heliocentric position in fixed mean-J2000 ecliptic
/// axes, in astronomical units.
///
/// [jdTT] is a Julian day on the TT time scale. The model supports
/// astronomical years -3000 through 3000.
List<double> asteroidHeliocentricPosition(Asteroid body, double jdTT) =>
    switch (body) {
      Asteroid.ceres => ceresHeliocentricPosition(jdTT),
      Asteroid.pallas => pallasHeliocentricPosition(jdTT),
      Asteroid.juno => junoHeliocentricPosition(jdTT),
      Asteroid.vesta => vestaHeliocentricPosition(jdTT),
      Asteroid.eros => erosHeliocentricPosition(jdTT),
      Asteroid.lilith1181 => lilith1181HeliocentricPosition(jdTT),
      Asteroid.chiron => chironHeliocentricPosition(jdTT),
      Asteroid.pholus => pholusHeliocentricPosition(jdTT),
      Asteroid.nessus => nessusHeliocentricPosition(jdTT),
    };

/// Returns the geometric geocentric position in fixed mean-J2000 ecliptic
/// axes, in astronomical units.
///
/// [accuracy] selects the Earth ephemeris used for the geocentric subtraction;
/// it does not change the asteroid model itself.
List<double> asteroidGeocentricPosition(
  Asteroid body,
  double jdTT, {
  Accuracy accuracy = Accuracy.accurate,
}) => _geocentric(asteroidHeliocentricPosition(body, jdTT), jdTT, accuracy);

List<double> _geocentric(
  List<double> asteroid,
  double jdTT,
  Accuracy accuracy,
) {
  final earth = earthHeliocentricPosition(jdTT, accuracy: accuracy);
  return List<double>.unmodifiable([
    asteroid[0] - earth[0],
    asteroid[1] - earth[1],
    asteroid[2] - earth[2],
  ]);
}

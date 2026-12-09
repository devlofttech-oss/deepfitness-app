import 'dart:math' as math;

import 'package:deepfitness/core/models/member.dart';

/// Standard conversion factor matching international avoirdupois pound.
const double kgPerPound = 0.45359237;
const double poundsPerKg = 1 / kgPerPound;

double kgToDisplay(double kg, WeightUnit unit) =>
    unit == WeightUnit.lb ? kg * poundsPerKg : kg;

double displayToKg(double display, WeightUnit unit) =>
    unit == WeightUnit.lb ? display * kgPerPound : display;

String weightUnitLabel(WeightUnit unit) =>
    unit == WeightUnit.lb ? 'lb' : 'kg';

/// Formats a stored kg value in [unit], trimming trailing `.0` when exact.
String formatWeightNumber(double kg, WeightUnit unit) {
  final value = kgToDisplay(kg, unit);
  final rounded = (value * 10).round() / 10;
  return rounded == rounded.roundToDouble()
      ? rounded.round().toString()
      : rounded.toStringAsFixed(1);
}

/// A whole number with thousands separated: `3,180`.
String formatGroupedWhole(num value) {
  final digits = value.round().abs().toString();
  final grouped = digits.replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => ',',
  );
  return value < 0 ? '-$grouped' : grouped;
}

String formatWeight(double kg, WeightUnit unit) =>
    '${formatWeightNumber(kg, unit)} ${weightUnitLabel(unit)}';

double? computeBmi({required double heightCm, required double weightKg}) {
  if (heightCm <= 0 || weightKg <= 0) return null;
  final meters = heightCm / 100.0;
  return weightKg / math.pow(meters, 2);
}

String bmiCategoryLabel(double? bmi) {
  if (bmi == null) return 'ADD HEIGHT';
  if (bmi < 18.5) return 'UNDERWEIGHT';
  if (bmi < 25.0) return 'HEALTHY';
  if (bmi < 30.0) return 'OVERWEIGHT';
  return 'OBESE';
}

String bmiRangeDescription(double? bmi) {
  if (bmi == null) return 'Enter height & weight to calculate';
  if (bmi < 18.5) return 'Below 18.5 · Underweight range';
  if (bmi < 25.0) return 'Normal range · 18.5 – 24.9';
  if (bmi < 30.0) return '25.0 – 29.9 · Overweight range';
  return '30.0+ · Obese range';
}

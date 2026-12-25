import 'package:flutter/material.dart';
import 'report.dart';

/// One health measurement entered by the patient.
class Reading {
  final String? id;
  final String type; // Heart, Blood Pressure, Sugar
  final double value; // bpm / systolic / mg/dL
  final double? value2; // diastolic (Blood Pressure only)
  final DateTime date;

  const Reading({
    this.id,
    required this.type,
    required this.value,
    this.value2,
    required this.date,
  });

  Map<String, Object?> toJson() => {
        'id': id,
        'type': type,
        'value': value,
        'value2': value2,
        'recorded_at': date.toIso8601String(),
      };

  factory Reading.fromMap(Map<String, Object?> m) => Reading(
        id: m['id']?.toString(),
        type: m['type'] as String,
        value: (m['value'] as num).toDouble(),
        value2: (m['value2'] as num?)?.toDouble(),
        date: DateTime.parse(m['recorded_at'] as String),
      );

  String get display {
    String f(double v) =>
        v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(1);
    return value2 == null ? f(value) : '${f(value)}/${f(value2!)}';
  }
}

class ReadingInfo {
  final String title;
  final String unit;
  final double normalMin;
  final double normalMax;
  const ReadingInfo(this.title, this.unit, this.normalMin, this.normalMax);
}

const kReadingInfo = {
  'Heart': ReadingInfo('Resting Heart Rate', 'bpm', 60, 100),
  'Blood Pressure': ReadingInfo('Blood Pressure (systolic)', 'mmHg', 90, 120),
  'Sugar': ReadingInfo('Fasting Blood Sugar', 'mg/dL', 70, 100),
};

const _m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
String shortDate(DateTime d) => '${d.day} ${_m[d.month - 1]}';

class ReadingInsight {
  final String status;
  final String message;
  final Color color;
  const ReadingInsight(this.status, this.message, this.color);
}

/// Simple rule-based "AI" analysis of a patient's readings.
ReadingInsight analyzeReadings(String type, List<Reading> readings) {
  final info = kReadingInfo[type]!;
  final latest = readings.last;

  var status = 'Normal';
  if (latest.value < info.normalMin) {
    status = 'Low';
  } else if (latest.value > info.normalMax * 1.15) {
    status = 'High';
  } else if (latest.value > info.normalMax) {
    status = 'Slightly high';
  }
  if (type == 'Blood Pressure' && latest.value2 != null) {
    if (latest.value2! > 90 && status != 'High') {
      status = 'High';
    } else if (latest.value2! > 80 && status == 'Normal') {
      status = 'Slightly high';
    }
  }

  final color = status == 'Normal'
      ? Colors.green
      : status == 'Slightly high'
          ? Colors.orange
          : Colors.red;

  var msg = 'Latest ${latest.display} ${info.unit} is ${status.toLowerCase()}.';
  if (readings.length >= 2) {
    final first = readings.first;
    final pct = (latest.value - first.value) / first.value * 100;
    if (pct.abs() < 1) {
      msg += ' Stable since ${formatDate(first.date)}.';
    } else {
      msg += ' ${pct > 0 ? "Up" : "Down"} ${pct.abs().toStringAsFixed(0)}% '
          'since ${formatDate(first.date)}.';
    }
  } else {
    msg += ' Add more readings to see a trend.';
  }
  if (status != 'Normal') {
    msg += ' Consider discussing this with your doctor.';
  }
  return ReadingInsight(status, msg, color);
}

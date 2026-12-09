import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:deepfitness/core/models/progress_items.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Measurement parses numeric and string weights and computes delta', () {
    final prev = Measurement.fromMap('m1', {
      'memberId': 'u1',
      'weight': '75.5 kg',
      'measuredAt': Timestamp.fromDate(DateTime.utc(2026, 12, 1)),
      'notes': 'Joining weight',
    });
    final curr = Measurement.fromMap('m2', {
      'memberId': 'u1',
      'weight': 74.0,
      'measuredAt': Timestamp.fromDate(DateTime.utc(2026, 12, 8)),
    });

    expect(prev.weightKg, 75.5);
    expect(prev.notes, 'Joining weight');
    expect(curr.deltaFrom(prev), closeTo(-1.5, 0.001));
    expect(curr.deltaFrom(null), isNull);
  });

  test('ProgressPhoto parses optional weightKg, angle, and note', () {
    final photo = ProgressPhoto.fromMap('p1', {
      'memberId': 'u1',
      'storagePath': 'members/u1/progress/p1.jpg',
      'takenAt': Timestamp.fromDate(DateTime.utc(2026, 12, 8)),
      'weightKg': 74,
      'angle': 'front',
      'note': 'Week 4 check-in',
    });
    final minimal = ProgressPhoto.fromMap('p2', {
      'memberId': 'u1',
      'storagePath': 'members/u1/progress/p2.jpg',
      'takenAt': Timestamp.fromDate(DateTime.utc(2026, 12, 9)),
    });

    expect(photo.weightKg, 74.0);
    expect(photo.angle, 'front');
    expect(photo.note, 'Week 4 check-in');
    expect(minimal.weightKg, isNull);
  });

  test('ExerciseNote builds deterministic document ids', () {
    expect(ExerciseNote.docId('member-1', 'squat'), 'member-1_squat');
    final note = ExerciseNote.fromMap('member-1_squat', {
      'memberId': 'member-1',
      'exerciseId': 'squat',
      'text': 'Depth below parallel',
    });
    expect(note.text, 'Depth below parallel');
    expect(ExerciseNote.maxLength, 500);
  });
}

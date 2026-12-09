import 'package:cloud_firestore/cloud_firestore.dart';

/// Fields every document in the project carries.
///
/// Timestamps are always written with [FieldValue.serverTimestamp] so the
/// device clock can never put a document out of order, and deletion is a
/// `deletedAt` stamp rather than a removal.
class BaseFields {
  const BaseFields({
    required this.id,
    this.createdAt,
    this.updatedAt,
    this.createdBy,
    this.deletedAt,
    this.updatedBy,
    this.deletedBy,
  });

  /// Reads the base fields from a document, defaulting every one of them.
  ///
  /// Documents written by older builds of the app may predate any of these,
  /// so a missing field reads as null instead of throwing.
  factory BaseFields.fromMap(String id, Map<String, dynamic> data) {
    return BaseFields(
      id: id,
      createdAt: readTimestamp(data['createdAt']),
      updatedAt: readTimestamp(data['updatedAt']),
      createdBy: data['createdBy'] as String?,
      deletedAt: readTimestamp(data['deletedAt']),
      updatedBy: data['updatedBy'] as String?,
      deletedBy: data['deletedBy'] as String?,
    );
  }

  final String id;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final String? createdBy;
  final DateTime? deletedAt;

  /// The staff uid behind the last dashboard edit. Null on documents
  /// written before the stamp existed, and on member writes.
  final String? updatedBy;

  /// The staff uid that soft-deleted the document.
  final String? deletedBy;

  bool get isDeleted => deletedAt != null;

  /// The server-stamped fields for a document being created.
  static Map<String, Object?> onCreate({String? createdBy}) => {
    'createdAt': FieldValue.serverTimestamp(),
    'updatedAt': FieldValue.serverTimestamp(),
    'createdBy': ?createdBy,
    'deletedAt': null,
  };

  /// The server-stamped fields for a document being updated.
  ///
  /// [by] is the staff uid for a dashboard edit. It is written only when
  /// given: a member write must never carry `updatedBy`, not even as null,
  /// because the rules treat a new key as a change and refuse it.
  static Map<String, Object?> onUpdate({String? by}) => {
    'updatedAt': FieldValue.serverTimestamp(),
    if (by != null && by.isNotEmpty) 'updatedBy': by,
  };

  /// The soft delete: the document stays, the queries stop returning it.
  /// Only staff delete, so who did it is always recorded.
  static Map<String, Object?> onDelete({String? by}) => {
    'deletedAt': FieldValue.serverTimestamp(),
    'deletedBy': by,
    'updatedAt': FieldValue.serverTimestamp(),
    if (by != null && by.isNotEmpty) 'updatedBy': by,
  };

  /// Undoes a soft delete; the document shows in the lists again.
  static Map<String, Object?> onRestore({String? by}) => {
    'deletedAt': null,
    'deletedBy': null,
    ...onUpdate(by: by),
  };
}

/// Reads a Firestore value that should be a time, whatever shape it arrived in.
///
/// A field written moments ago can still be a pending server timestamp, and
/// older documents may hold a millisecond count, so neither case throws.
DateTime? readTimestamp(Object? value) {
  if (value is Timestamp) return value.toDate();
  if (value is DateTime) return value;
  if (value is int) return DateTime.fromMillisecondsSinceEpoch(value);
  if (value is String) return DateTime.tryParse(value);
  return null;
}

/// Reads a field that should be a whole number, whatever shape it arrived in.
///
/// A plain `as num?` cast looks safe and is not: casting a String to `num?`
/// throws rather than yielding null, so one document with `"8"` where 8 was
/// meant takes down the whole screen that reads it. Not every document is
/// written by this app — seed scripts, imports and the dashboard have all
/// put strings in numeric fields — so the parse has to survive it.
///
/// Digits are taken from the front of a string, which is what makes `"45s"`
/// read as 45 instead of falling back and silently losing the number.
int readInt(Object? value, int fallback) {
  if (value is num) return value.toInt();
  if (value is String) {
    final match = RegExp(r'-?\d+').firstMatch(value);
    if (match != null) return int.tryParse(match.group(0)!) ?? fallback;
  }
  return fallback;
}

/// Reads a numeric field defensively as a double, surviving ints or strings.
double readDouble(Object? value, double fallback) {
  if (value is num) return value.toDouble();
  if (value is String) {
    final match = RegExp(r'-?\d+(?:\.\d+)?').firstMatch(value);
    if (match != null) return double.tryParse(match.group(0)!) ?? fallback;
  }
  return fallback;
}

/// Reads a list field, defaulting to empty rather than throwing on a document
/// written before the field existed.
List<String> readStringList(Object? value) {
  if (value is Iterable) {
    return value.whereType<String>().toList(growable: false);
  }
  return const [];
}

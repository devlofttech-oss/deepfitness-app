import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:deepfitness/core/models/base_fields.dart';
import 'package:deepfitness/core/utils/ist_time.dart';

/// One row of the gym opening schedule from `config/gym.hours[]`.
class GymHoursEntry {
  const GymHoursEntry({
    required this.day,
    required this.time,
    this.days = const [],
    this.openMinutes = 0,
    this.closeMinutes = 0,
    this.isHoliday = false,
  });

  factory GymHoursEntry.fromMap(Map<String, dynamic> data) {
    final rawDays = data['days'];
    final days = rawDays is Iterable
        ? rawDays
              .whereType<num>()
              .map((n) => n.toInt())
              .where((d) => d >= 1 && d <= 7)
              .toList(growable: false)
        : const <int>[];
    return GymHoursEntry(
      day: (data['day'] as String?) ?? '',
      time: (data['time'] as String?) ?? '',
      days: days,
      openMinutes: readInt(data['openMinutes'], 0),
      closeMinutes: readInt(data['closeMinutes'], 0),
      isHoliday: data['isHoliday'] == true,
    );
  }

  final String day;
  final String time;

  /// ISO weekdays (`DateTime.monday`..`DateTime.sunday`) covered by this row.
  final List<int> days;
  final int openMinutes;
  final int closeMinutes;
  final bool isHoliday;

  /// Whether this schedule row applies on [now] in IST and is currently open.
  bool isOpenAt(DateTime now) {
    if (isHoliday || days.isEmpty || closeMinutes <= openMinutes) return false;
    final ist = toIst(now);
    if (!days.contains(ist.weekday)) return false;
    final minuteOfDay = ist.hour * 60 + ist.minute;
    return minuteOfDay >= openMinutes && minuteOfDay < closeMinutes;
  }

  Map<String, Object?> toMap() => {
    'day': day,
    'time': time,
    'days': days,
    'openMinutes': openMinutes,
    'closeMinutes': closeMinutes,
    'isHoliday': isHoliday,
  };
}

/// Gym details stored at `config/gym`. Every field defaults cleanly so the
/// Gym Info screen renders even before `seed-gym-config.js` is run.
class GymInfo {
  const GymInfo({
    this.name = 'Deep Fitness',
    this.headline = 'Deep Fitness Mysore',
    this.description = '',
    this.address = 'Saraswathipuram, Mysuru 570009',
    this.lat,
    this.lng,
    this.mapsUrl = '',
    this.phone = '',
    this.whatsapp = '',
    this.email = '',
    this.holidayHours = '',
    this.hours = const [],
  });

  factory GymInfo.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> snapshot,
    SnapshotOptions? _,
  ) {
    return GymInfo.fromMap(snapshot.data() ?? const <String, dynamic>{});
  }

  factory GymInfo.fromMap(Map<String, dynamic> data) {
    final rawHours = data['hours'];
    final hours = rawHours is Iterable
        ? rawHours
              .whereType<Map>()
              .map(
                (entry) =>
                    GymHoursEntry.fromMap(Map<String, dynamic>.from(entry)),
              )
              .toList(growable: false)
        : const <GymHoursEntry>[];

    final rawLat = data['lat'];
    final rawLng = data['lng'];
    final parsedLat = rawLat == null ? null : readDouble(rawLat, double.nan);
    final parsedLng = rawLng == null ? null : readDouble(rawLng, double.nan);

    return GymInfo(
      name: (data['name'] as String?) ?? 'Deep Fitness',
      headline: (data['headline'] as String?) ?? 'Deep Fitness Mysore',
      description: (data['description'] as String?) ?? '',
      address: (data['address'] as String?) ?? 'Saraswathipuram, Mysuru 570009',
      lat: parsedLat != null && !parsedLat.isNaN ? parsedLat : null,
      lng: parsedLng != null && !parsedLng.isNaN ? parsedLng : null,
      mapsUrl: (data['mapsUrl'] as String?) ?? '',
      phone: (data['phone'] as String?) ?? '',
      whatsapp: (data['whatsapp'] as String?) ?? '',
      email: (data['email'] as String?) ?? '',
      holidayHours: (data['holidayHours'] as String?) ?? '',
      hours: hours,
    );
  }

  final String name;
  final String headline;
  final String description;
  final String address;
  final double? lat;
  final double? lng;
  final String mapsUrl;
  final String phone;
  final String whatsapp;
  final String email;
  final String holidayHours;
  final List<GymHoursEntry> hours;

  bool isOpenAt(DateTime now) => hours.any((entry) => entry.isOpenAt(now));

  Map<String, Object?> toFirestore() => {
    'name': name.trim(),
    'headline': headline.trim(),
    'description': description.trim(),
    'address': address.trim(),
    'lat': lat,
    'lng': lng,
    'mapsUrl': mapsUrl.trim(),
    'phone': phone.trim(),
    'whatsapp': whatsapp.trim(),
    'email': email.trim(),
    'holidayHours': holidayHours.trim(),
    'hours': [for (final h in hours) h.toMap()],
  };
}

/// One help item from `config/faq.items[]`.
class FaqItem {
  const FaqItem({
    required this.question,
    required this.answer,
    this.order = 0,
  });

  factory FaqItem.fromMap(Map<String, dynamic> data) {
    return FaqItem(
      question: (data['question'] as String?) ?? '',
      answer: (data['answer'] as String?) ?? '',
      order: readInt(data['order'], 0),
    );
  }

  final String question;
  final String answer;
  final int order;

  static List<FaqItem> listFromMap(Map<String, dynamic> data) {
    final raw = data['items'];
    if (raw is! Iterable) return const [];
    final items = raw
        .whereType<Map>()
        .map((item) => FaqItem.fromMap(Map<String, dynamic>.from(item)))
        .where((item) => item.question.isNotEmpty)
        .toList(growable: false)
      ..sort((a, b) => a.order.compareTo(b.order));
    return items;
  }
}

/// Public trainer/admin card from `staff_directory/{uid}`.
class StaffMember {
  const StaffMember({
    required this.id,
    this.name = '',
    this.phone,
    this.whatsapp,
    this.photoUrl,
    this.role = 'trainer',
    this.bio,
    this.specialty,
  });

  factory StaffMember.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> snapshot,
    SnapshotOptions? _,
  ) {
    return StaffMember.fromMap(
      snapshot.id,
      snapshot.data() ?? const <String, dynamic>{},
    );
  }

  factory StaffMember.fromMap(String id, Map<String, dynamic> data) {
    return StaffMember(
      id: id,
      name: (data['name'] as String?) ?? '',
      phone: data['phone'] as String?,
      whatsapp: data['whatsapp'] as String?,
      photoUrl: data['photoUrl'] as String?,
      role: (data['role'] as String?) ?? 'trainer',
      bio: data['bio'] as String?,
      specialty: data['specialty'] as String?,
    );
  }

  final String id;
  final String name;
  final String? phone;
  final String? whatsapp;
  final String? photoUrl;
  final String role;
  final String? bio;
  final String? specialty;
}

/// Categories accepted by `feedback` security rules.
enum FeedbackCategory {
  suggestion('Suggestion'),
  bug('Something broken'),
  classes('Classes'),
  billing('Billing');

  const FeedbackCategory(this.label);

  final String label;

  static FeedbackCategory fromName(Object? value) {
    return FeedbackCategory.values.firstWhere(
      (cat) => cat.name == value,
      orElse: () => FeedbackCategory.suggestion,
    );
  }
}

/// Member-submitted feedback item from `feedback/{id}`.
class MemberFeedback {
  const MemberFeedback({
    required this.id,
    required this.memberId,
    required this.category,
    required this.rating,
    required this.message,
    this.contactOk = true,
    this.appVersion,
    this.platform,
    this.createdAt,
  });

  factory MemberFeedback.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> snapshot,
    SnapshotOptions? _,
  ) {
    return MemberFeedback.fromMap(
      snapshot.id,
      snapshot.data() ?? const <String, dynamic>{},
    );
  }

  factory MemberFeedback.fromMap(String id, Map<String, dynamic> data) {
    return MemberFeedback(
      id: id,
      memberId: (data['memberId'] as String?) ?? '',
      category: FeedbackCategory.fromName(data['category']),
      rating: readInt(data['rating'], 5).clamp(1, 5),
      message: (data['message'] as String?) ?? '',
      contactOk: data['contactOk'] == true,
      appVersion: data['appVersion'] as String?,
      platform: data['platform'] as String?,
      createdAt: readTimestamp(data['createdAt']),
    );
  }

  final String id;
  final String memberId;
  final FeedbackCategory category;
  final int rating;
  final String message;
  final bool contactOk;
  final String? appVersion;
  final String? platform;
  final DateTime? createdAt;
}

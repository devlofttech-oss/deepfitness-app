import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:deepfitness/core/models/base_fields.dart';

/// Whether a membership is currently usable.
///
/// A lapsed membership is a state on the document, never a sign-out: the
/// member keeps read access to their own history and sees a renewal screen.
enum MembershipStatus {
  active,
  lapsed,
  suspended;

  static MembershipStatus fromName(Object? value) {
    return MembershipStatus.values.firstWhere(
      (status) => status.name == value,
      orElse: () => MembershipStatus.active,
    );
  }
}

/// The role a signed-in user holds.
///
/// This mirrors the `role` custom claim on the Firebase token. It is set by a
/// Cloud Function and is never a field the client can write.
enum UserRole {
  member,
  trainer,
  admin;

  static UserRole fromClaim(Object? value) {
    return UserRole.values.firstWhere(
      (role) => role.name == value,
      orElse: () => UserRole.member,
    );
  }

  bool get isStaff => this == UserRole.trainer || this == UserRole.admin;
}

/// Display weight unit. All weights are stored in kilograms in Firestore.
enum WeightUnit {
  kg,
  lb;

  static WeightUnit fromName(Object? value) {
    return WeightUnit.values.firstWhere(
      (unit) => unit.name == value,
      orElse: () => WeightUnit.kg,
    );
  }
}

/// Member's chosen appearance theme.
enum AppThemeMode {
  light,
  dark,
  system;

  static AppThemeMode fromName(Object? value) {
    return AppThemeMode.values.firstWhere(
      (mode) => mode.name == value,
      orElse: () => AppThemeMode.dark,
    );
  }
}

/// Known fitness goals offered in the app.
abstract final class MemberGoal {
  static const loseWeight = 'lose_weight';
  static const buildMuscle = 'build_muscle';
  static const getStronger = 'get_stronger';
  static const stayActive = 'stay_active';

  static const all = [loseWeight, buildMuscle, getStronger, stayActive];

  static String labelFor(String value) => switch (value) {
    loseWeight => 'Lose weight',
    buildMuscle => 'Build muscle',
    getStronger => 'Get stronger',
    stayActive => 'Stay active',
    _ => value,
  };
}

/// Member's emergency contact card.
class EmergencyContact {
  const EmergencyContact({
    this.name = '',
    this.relationship = '',
    this.phone = '',
  });

  factory EmergencyContact.fromMap(Object? raw) {
    if (raw is! Map) return const EmergencyContact();
    return EmergencyContact(
      name: (raw['name'] as String?) ?? '',
      relationship: (raw['relationship'] as String?) ?? '',
      phone: (raw['phone'] as String?) ?? '',
    );
  }

  final String name;
  final String relationship;
  final String phone;

  bool get isEmpty =>
      name.trim().isEmpty && relationship.trim().isEmpty && phone.trim().isEmpty;

  Map<String, Object?> toMap() => {
    'name': name.trim(),
    'relationship': relationship.trim(),
    'phone': phone.trim(),
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is EmergencyContact &&
          other.name == name &&
          other.relationship == relationship &&
          other.phone == phone;

  @override
  int get hashCode => Object.hash(name, relationship, phone);
}

/// Per-category notification toggles in Settings.
///
/// Essential notifications (booking confirmations, promotions, cancellations,
/// event updates, membership lapse) bypass these toggles.
class NotificationPrefs {
  const NotificationPrefs({
    this.reminders = true,
    this.announcements = true,
    this.leaderboard = true,
  });

  factory NotificationPrefs.fromMap(
    Object? raw, {
    bool legacyEnabled = true,
  }) {
    if (raw is! Map) {
      return NotificationPrefs(
        reminders: legacyEnabled,
        announcements: legacyEnabled,
        leaderboard: legacyEnabled,
      );
    }
    return NotificationPrefs(
      reminders: (raw['reminders'] as bool?) ?? legacyEnabled,
      announcements: (raw['announcements'] as bool?) ?? legacyEnabled,
      leaderboard: (raw['leaderboard'] as bool?) ?? legacyEnabled,
    );
  }

  final bool reminders;
  final bool announcements;
  final bool leaderboard;

  bool get anyEnabled => reminders || announcements || leaderboard;

  Map<String, Object?> toMap() => {
    'reminders': reminders,
    'announcements': announcements,
    'leaderboard': leaderboard,
  };

  NotificationPrefs copyWith({
    bool? reminders,
    bool? announcements,
    bool? leaderboard,
  }) {
    return NotificationPrefs(
      reminders: reminders ?? this.reminders,
      announcements: announcements ?? this.announcements,
      leaderboard: leaderboard ?? this.leaderboard,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is NotificationPrefs &&
          other.reminders == reminders &&
          other.announcements == announcements &&
          other.leaderboard == leaderboard;

  @override
  int get hashCode => Object.hash(reminders, announcements, leaderboard);
}

/// A gym member. The document id is the Firebase UID.
class Member {
  const Member({
    required this.base,
    required this.name,
    required this.membershipStatus,
    this.phone,
    this.email,
    this.photoUrl,
    this.joinedAt,
    this.expiryDate,
    this.fcmTokens = const [],
    this.notificationsEnabled = true,
    this.role = UserRole.member,
    this.mustChangePassword = false,
    this.memberNumber,
    this.planLabel,
    this.goal = '',
    this.gender,
    this.age,
    this.heightCm = 0,
    this.currentWeight = 0,
    this.trainerId,
    this.trainerName,
    this.emergencyContact,
    this.preferredUnit = WeightUnit.kg,
    this.themeMode = AppThemeMode.dark,
    this.notificationPrefs = const NotificationPrefs(),
    this.showOnLeaderboard = false,
    this.referralCode,
    this.profileCompletedAt,
    this.whatsapp,
    this.bio,
    this.specialty,
    this.erpMemberId,
  });

  /// Builds a member from a Firestore document.
  ///
  /// Every field defaults, because the app is already live and documents
  /// written by an older build will be missing whatever was added since.
  factory Member.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> snapshot,
    SnapshotOptions? _,
  ) {
    return Member.fromMap(
      snapshot.data() ?? const <String, dynamic>{},
      snapshot.id,
    );
  }

  /// Parses a member from a plain document map, so parsing is unit-testable
  /// against legacy fixtures without standing up a Firestore snapshot.
  factory Member.fromMap(Map<String, dynamic> data, String id) {
    final legacyEnabled = (data['notificationsEnabled'] as bool?) ?? true;
    final rawContact = data['emergencyContact'];
    final contact = rawContact is Map
        ? EmergencyContact.fromMap(rawContact)
        : null;
    final rawMemberNumber = data['memberNumber'];
    return Member(
      base: BaseFields.fromMap(id, data),
      name: (data['name'] as String?) ?? '',
      membershipStatus: MembershipStatus.fromName(data['membershipStatus']),
      phone: data['phone'] as String?,
      email: data['email'] as String?,
      photoUrl: data['photoUrl'] as String?,
      joinedAt: readTimestamp(data['joinedAt']),
      expiryDate: readTimestamp(data['expiryDate']),
      fcmTokens: readStringList(data['fcmTokens']),
      notificationsEnabled: legacyEnabled,
      role: UserRole.fromClaim(data['role']),
      mustChangePassword: (data['mustChangePassword'] as bool?) ?? false,
      memberNumber: rawMemberNumber == null
          ? null
          : readInt(rawMemberNumber, 0),
      planLabel: data['planLabel'] as String?,
      goal: (data['goal'] as String?) ?? '',
      gender: data['gender'] as String?,
      age: data['age'] == null ? null : readInt(data['age'], 0),
      heightCm: readDouble(data['heightCm'], 0),
      currentWeight: readDouble(data['currentWeight'], 0),
      trainerId: data['trainerId'] as String?,
      trainerName: data['trainerName'] as String?,
      emergencyContact: contact == null || contact.isEmpty ? null : contact,
      preferredUnit: WeightUnit.fromName(data['preferredUnit']),
      themeMode: AppThemeMode.fromName(data['themeMode']),
      notificationPrefs: NotificationPrefs.fromMap(
        data['notificationPrefs'],
        legacyEnabled: legacyEnabled,
      ),
      showOnLeaderboard: (data['showOnLeaderboard'] as bool?) ?? false,
      referralCode: data['referralCode'] as String?,
      profileCompletedAt: readTimestamp(data['profileCompletedAt']),
      whatsapp: data['whatsapp'] as String?,
      bio: data['bio'] as String?,
      specialty: data['specialty'] as String?,
      erpMemberId: data['erpMemberId'] as String?,
    );
  }

  /// Set by createMember: the admin chose the password and it was sent in
  /// the invite, so the app asks for a new one before anything else.
  final bool mustChangePassword;

  /// The role `setUserRole` last copied onto the document, for display
  /// only. Access is decided by the token's claim, never by this field.
  final UserRole role;

  final BaseFields base;
  final String name;
  final MembershipStatus membershipStatus;
  final String? phone;
  final String? email;
  final String? photoUrl;
  final DateTime? joinedAt;
  final DateTime? expiryDate;
  final List<String> fcmTokens;
  final bool notificationsEnabled;

  /// Sequential gym member ID (e.g. 1042), allocated by `createMember`.
  final int? memberNumber;

  /// Staff-entered plan name (e.g. "Annual"), or null if derived from expiry.
  final String? planLabel;

  /// Fitness goal key (see [MemberGoal]) or legacy label.
  final String goal;
  final String? gender;
  final int? age;
  final double heightCm;
  final double currentWeight;
  final String? trainerId;
  final String? trainerName;
  final EmergencyContact? emergencyContact;
  final WeightUnit preferredUnit;
  final AppThemeMode themeMode;
  final NotificationPrefs notificationPrefs;
  final bool showOnLeaderboard;
  final String? referralCode;
  final DateTime? profileCompletedAt;
  final String? whatsapp;
  final String? bio;
  final String? specialty;
  final String? erpMemberId;

  String get id => base.id;

  /// True once the expiry date has passed, whatever the stored status says.
  ///
  /// The status is maintained by a scheduled function, so between the expiry
  /// moment and the next run the date is the more truthful of the two.
  bool get isLapsed {
    if (membershipStatus != MembershipStatus.active) return true;
    final expiry = expiryDate;
    return expiry != null && expiry.isBefore(DateTime.now());
  }

  /// Plan label for the membership card: explicit staff label if set,
  /// otherwise derived from the membership span, or 'Member' as fallback.
  String get effectivePlanLabel {
    final explicit = planLabel?.trim() ?? '';
    if (explicit.isNotEmpty) return explicit;
    final joined = joinedAt;
    final expiry = expiryDate;
    if (joined != null && expiry != null && expiry.isAfter(joined)) {
      final days = expiry.difference(joined).inDays;
      if (days >= 330) return 'Annual';
      if (days >= 160) return 'Half-Yearly';
      if (days >= 75) return 'Quarterly';
      if (days >= 20) return 'Monthly';
      return 'Pass';
    }
    return 'Member';
  }

  /// Body Mass Index computed from [heightCm] and [currentWeight], or null
  /// when either measurement is missing. Never stored in Firestore.
  double? get bmi {
    if (heightCm <= 0 || currentWeight <= 0) return null;
    final meters = heightCm / 100.0;
    return currentWeight / math.pow(meters, 2);
  }

  /// Classification label for [bmi], or null when [bmi] is unavailable.
  String? get bmiCategory {
    final value = bmi;
    if (value == null) return null;
    if (value < 18.5) return 'Underweight';
    if (value < 25.0) return 'Healthy';
    if (value < 30.0) return 'Overweight';
    return 'Obese';
  }

  /// Whether the member has completed body & goal details.
  bool get hasCompletedBodyProfile =>
      profileCompletedAt != null || (heightCm > 0 && currentWeight > 0);

  /// The fields a member is allowed to change about themselves.
  ///
  /// Deliberately narrow: `membershipStatus`, `expiryDate`, `memberNumber`
  /// and the base audit fields are staff-owned and the security rules reject
  /// them here.
  Map<String, Object?> toProfileUpdate() => {
    'name': name,
    if (phone != null) 'phone': phone,
    if (email != null) 'email': email,
    if (photoUrl != null) 'photoUrl': photoUrl,
    ...BaseFields.onUpdate(),
  };

  Member copyWith({
    String? name,
    String? phone,
    String? email,
    String? photoUrl,
    MembershipStatus? membershipStatus,
    DateTime? expiryDate,
    List<String>? fcmTokens,
    bool? notificationsEnabled,
    String? goal,
    double? heightCm,
    double? currentWeight,
    EmergencyContact? emergencyContact,
    WeightUnit? preferredUnit,
    AppThemeMode? themeMode,
    NotificationPrefs? notificationPrefs,
    bool? showOnLeaderboard,
    DateTime? profileCompletedAt,
  }) {
    return Member(
      base: base,
      name: name ?? this.name,
      membershipStatus: membershipStatus ?? this.membershipStatus,
      phone: phone ?? this.phone,
      email: email ?? this.email,
      photoUrl: photoUrl ?? this.photoUrl,
      joinedAt: joinedAt,
      expiryDate: expiryDate ?? this.expiryDate,
      fcmTokens: fcmTokens ?? this.fcmTokens,
      notificationsEnabled: notificationsEnabled ?? this.notificationsEnabled,
      role: role,
      mustChangePassword: mustChangePassword,
      memberNumber: memberNumber,
      planLabel: planLabel,
      goal: goal ?? this.goal,
      gender: gender,
      age: age,
      heightCm: heightCm ?? this.heightCm,
      currentWeight: currentWeight ?? this.currentWeight,
      trainerId: trainerId,
      trainerName: trainerName,
      emergencyContact: emergencyContact ?? this.emergencyContact,
      preferredUnit: preferredUnit ?? this.preferredUnit,
      themeMode: themeMode ?? this.themeMode,
      notificationPrefs: notificationPrefs ?? this.notificationPrefs,
      showOnLeaderboard: showOnLeaderboard ?? this.showOnLeaderboard,
      referralCode: referralCode,
      profileCompletedAt: profileCompletedAt ?? this.profileCompletedAt,
      whatsapp: whatsapp,
      bio: bio,
      specialty: specialty,
    );
  }
}

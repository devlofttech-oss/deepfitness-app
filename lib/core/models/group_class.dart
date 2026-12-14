import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:deepfitness/core/models/base_fields.dart';

/// Where a class video is hosted. The file itself is never uploaded: the
/// app stores the provider and the id/link and builds the player URL.
enum VideoProvider {
  drive,
  youtube,
  vimeo,
  direct;

  String get label => switch (this) {
    VideoProvider.drive => 'Google Drive',
    VideoProvider.youtube => 'YouTube',
    VideoProvider.vimeo => 'Vimeo',
    VideoProvider.direct => 'Direct MP4 / URL',
  };

  static VideoProvider fromName(Object? value) {
    return VideoProvider.values.firstWhere(
      (provider) => provider.name == value,
      orElse: () => VideoProvider.youtube,
    );
  }
}

/// An upcoming / on-demand group class.
class GroupClass {
  const GroupClass({
    required this.base,
    required this.title,
    this.description = '',
    this.videoProvider = VideoProvider.drive,
    this.videoId = '',
    this.thumbnailUrl,
    this.durationMins = 0,
    this.instructor = '',
    this.category = '',
    this.level = '',
    this.published = true,
  });

  factory GroupClass.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> snapshot,
    SnapshotOptions? _,
  ) {
    return GroupClass.fromMap(
      snapshot.id,
      snapshot.data() ?? const <String, dynamic>{},
    );
  }

  factory GroupClass.fromMap(String id, Map<String, dynamic> data) {
    final videoId = (data['videoId'] as String?) ?? '';
    final rawProvider = data['videoProvider'];
    final lower = videoId.toLowerCase();
    final videoProvider = rawProvider != null
        ? VideoProvider.fromName(rawProvider)
        : lower.contains('drive.google.com')
        ? VideoProvider.drive
        : (lower.endsWith('.mp4') ||
              lower.endsWith('.webm') ||
              lower.endsWith('.mov') ||
              lower.contains('.mp4?'))
        ? VideoProvider.direct
        : VideoProvider.youtube;

    return GroupClass(
      base: BaseFields.fromMap(id, data),
      title: (data['title'] as String?) ?? '',
      description: (data['description'] as String?) ?? '',
      videoProvider: videoProvider,
      videoId: videoId,
      thumbnailUrl: data['thumbnailUrl'] as String?,
      durationMins: readInt(data['durationMins'], 0),
      instructor: (data['instructor'] as String?) ?? '',
      category: (data['category'] as String?) ?? '',
      level: (data['level'] as String?) ?? '',
      published: data['published'] != false,
    );
  }

  final BaseFields base;
  final String title;
  final String description;
  final VideoProvider videoProvider;
  final String videoId;
  final String? thumbnailUrl;
  final int durationMins;

  /// Who usually takes the class. A session's own instructor overrides it
  /// on the timetable when set.
  final String instructor;

  /// Optional class tag such as `Kettlebell flow` or `Mobility`.
  final String category;

  /// Optional difficulty / audience label such as `Beginner friendly`.
  final String level;

  /// Whether this class is published to members (`true` by default).
  final bool published;

  String get id => base.id;

  bool get hasVideo => videoId.isNotEmpty;

  static bool _isHttpUrl(String value) =>
      value.startsWith('http://') || value.startsWith('https://');

  /// Extracts a canonical file/video id from a pasted link, or returns bare
  /// ids and non-file Drive URLs (such as folders) trimmed as-is.
  static String extractVideoId(VideoProvider provider, String input) {
    final value = input.trim();
    if (provider == VideoProvider.direct) {
      return value;
    }
    if (value.isEmpty || (!value.contains('/') && !value.contains('?'))) {
      return value;
    }

    final uri = Uri.tryParse(value);
    if (uri == null) return value;

    if (provider == VideoProvider.drive) {
      final fromQuery = uri.queryParameters['id'];
      if (fromQuery != null && fromQuery.isNotEmpty) return fromQuery;

      final segments = uri.pathSegments.where((p) => p.isNotEmpty).toList();
      final dIndex = segments.indexOf('d');
      if (dIndex != -1 && dIndex + 1 < segments.length) {
        return segments[dIndex + 1];
      }
      return value;
    }

    if (provider == VideoProvider.youtube) {
      final fromQuery = uri.queryParameters['v'];
      if (fromQuery != null && fromQuery.isNotEmpty) return fromQuery;
    }

    final segments = uri.pathSegments.where((part) => part.isNotEmpty);
    return segments.isEmpty ? value : segments.last;
  }

  /// The URL the in-app player loads.
  ///
  /// Built here rather than stored, so a change of embed parameters does
  /// not mean rewriting every document. `playsinline` matters on iOS:
  /// without it the video takes over the screen, which is exactly the
  /// jump out of the app the document says to avoid.
  String get embedUrl => switch (videoProvider) {
    VideoProvider.drive =>
      _isHttpUrl(videoId)
          ? videoId
          : 'https://drive.google.com/file/d/$videoId/preview',
    VideoProvider.youtube =>
      _isHttpUrl(videoId)
          ? videoId
          : 'https://www.youtube.com/embed/$videoId?playsinline=1&rel=0',
    VideoProvider.vimeo =>
      _isHttpUrl(videoId)
          ? videoId
          : 'https://player.vimeo.com/video/$videoId?playsinline=1',
    VideoProvider.direct => videoId,
  };

  /// Direct shareable link for opening the class in the provider app/browser.
  String get openUrl => switch (videoProvider) {
    VideoProvider.drive =>
      _isHttpUrl(videoId)
          ? videoId
          : 'https://drive.google.com/file/d/$videoId/view',
    VideoProvider.youtube =>
      _isHttpUrl(videoId)
          ? videoId
          : 'https://www.youtube.com/watch?v=$videoId',
    VideoProvider.vimeo =>
      _isHttpUrl(videoId) ? videoId : 'https://vimeo.com/$videoId',
    VideoProvider.direct => videoId,
  };
}

/// Bookmarked on-demand class stored in `saved_videos/{uid}_{classId}`.
class SavedVideo {
  const SavedVideo({
    required this.id,
    required this.memberId,
    required this.classId,
    this.savedAt,
  });

  static String docId(String memberId, String classId) =>
      '${memberId}_$classId';

  factory SavedVideo.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> snapshot,
    SnapshotOptions? _,
  ) {
    return SavedVideo.fromMap(
      snapshot.id,
      snapshot.data() ?? const <String, dynamic>{},
    );
  }

  factory SavedVideo.fromMap(String id, Map<String, dynamic> data) {
    return SavedVideo(
      id: id,
      memberId: (data['memberId'] as String?) ?? '',
      classId: (data['classId'] as String?) ?? '',
      savedAt: readTimestamp(data['savedAt']) ?? readTimestamp(data['createdAt']),
    );
  }

  final String id;
  final String memberId;
  final String classId;
  final DateTime? savedAt;
}

/// Resume-watching playback position stored in `video_progress/{uid}_{classId}`.
class VideoProgress {
  const VideoProgress({
    required this.id,
    required this.memberId,
    required this.classId,
    required this.fraction,
    this.positionSeconds = 0,
    this.durationSeconds = 0,
    this.updatedAt,
  });

  static String docId(String memberId, String classId) =>
      '${memberId}_$classId';

  factory VideoProgress.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> snapshot,
    SnapshotOptions? _,
  ) {
    return VideoProgress.fromMap(
      snapshot.id,
      snapshot.data() ?? const <String, dynamic>{},
    );
  }

  factory VideoProgress.fromMap(String id, Map<String, dynamic> data) {
    final pos = readInt(data['positionSeconds'], 0);
    final dur = readInt(data['durationSeconds'], 0);
    final rawFraction = data['fraction'] ?? data['resumeFraction'];
    final parsed = rawFraction != null
        ? readDouble(rawFraction, 0)
        : (dur > 0 ? pos / dur : 0.0);
    return VideoProgress(
      id: id,
      memberId: (data['memberId'] as String?) ?? '',
      classId: (data['classId'] as String?) ?? '',
      fraction: parsed.clamp(0.0, 1.0).toDouble(),
      positionSeconds: pos,
      durationSeconds: dur,
      updatedAt: readTimestamp(data['updatedAt']),
    );
  }

  final String id;
  final String memberId;
  final String classId;

  /// Normalized watch fraction in `0.0..1.0`.
  final double fraction;
  final int positionSeconds;
  final int durationSeconds;
  final DateTime? updatedAt;

  bool get hasProgress => fraction > 0 && fraction < 0.98;
}

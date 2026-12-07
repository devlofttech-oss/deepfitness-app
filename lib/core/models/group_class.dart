import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:deepfitness/core/models/base_fields.dart';

/// Where a class video is hosted. The file itself is never uploaded: the
/// app stores the provider and the id/link and builds the player URL.
enum VideoProvider {
  drive,
  youtube,
  vimeo;

  String get label => switch (this) {
    VideoProvider.drive => 'Google Drive',
    VideoProvider.youtube => 'YouTube',
    VideoProvider.vimeo => 'Vimeo',
  };

  static VideoProvider fromName(Object? value) {
    return VideoProvider.values.firstWhere(
      (provider) => provider.name == value,
      orElse: () => VideoProvider.youtube,
    );
  }
}

/// An on-demand class video.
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
  });

  factory GroupClass.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> snapshot,
    SnapshotOptions? _,
  ) {
    final data = snapshot.data() ?? const <String, dynamic>{};
    final videoId = (data['videoId'] as String?) ?? '';
    final rawProvider = data['videoProvider'];
    final videoProvider =
        rawProvider == null && videoId.contains('drive.google.com')
        ? VideoProvider.drive
        : VideoProvider.fromName(rawProvider);

    return GroupClass(
      base: BaseFields.fromMap(snapshot.id, data),
      title: (data['title'] as String?) ?? '',
      description: (data['description'] as String?) ?? '',
      videoProvider: videoProvider,
      videoId: videoId,
      thumbnailUrl: data['thumbnailUrl'] as String?,
      durationMins: readInt(data['durationMins'], 0),
      instructor: (data['instructor'] as String?) ?? '',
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

  String get id => base.id;

  bool get hasVideo => videoId.isNotEmpty;

  static bool _isHttpUrl(String value) =>
      value.startsWith('http://') || value.startsWith('https://');

  /// Extracts a canonical file/video id from a pasted link, or returns bare
  /// ids and non-file Drive URLs (such as folders) trimmed as-is.
  static String extractVideoId(VideoProvider provider, String input) {
    final value = input.trim();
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
  };
}

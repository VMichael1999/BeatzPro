import 'dart:typed_data';

/// En web no hay archivos locales que etiquetar.
Future<void> writeAudioTags({
  required String filePath,
  required String? title,
  required String? artist,
  required String? album,
  required String? genre,
  required int? year,
  required int? trackNumber,
  required int? totalTracks,
  required Uint8List cover,
}) async {}

import 'dart:typed_data';

import 'package:audiotags/audiotags.dart';

/// Escribe las etiquetas ID3 y la carátula en el archivo descargado.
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
}) async {
  final tag = Tag(
      title: title,
      trackArtist: artist,
      album: album,
      year: year,
      trackNumber: trackNumber,
      trackTotal: totalTracks,
      albumArtist: artist,
      genre: genre,
      pictures: [
        Picture(
            bytes: cover,
            mimeType: MimeType.png,
            pictureType: PictureType.coverFront)
      ]);
  await AudioTags.write(filePath, tag);
}

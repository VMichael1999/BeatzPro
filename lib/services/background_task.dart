import 'dart:core';
import 'dart:isolate';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';

import '/services/stream_service.dart';

//Not in use for now
// Future<List<String>?> getSongUrlFromPiped(String songId,
//     {String defaultUrl = "https://pipedapi.kavin.rocks"}) async {
//   try {
//     if (songId.substring(0, 4) == "MPED") {
//       songId = songId.substring(4);
//     }
//     final response = await Dio().get("$defaultUrl/streams/$songId");
//     if (response.statusCode == 200) {
//       final audioStream = response.data["audioStreams"] as List;
//       final x =
//           audioStream.firstWhere((item) => (item['itag'].toString() == "251"));

//       final y =
//           audioStream.firstWhere((item) => (item['itag'].toString() == "251"));

//       return [y['url'], x['url']];
//     } else {
//       return null;
//     }
//   } catch (e) {
//     return null;
//   }
// }

Future<List<String>?> getSongUrlFromExplode(String songId) async {
  if (songId.substring(0, 4) == "MPED") {
    songId = songId.substring(4);
  }
  final streamProvider = await StreamProvider.fetch(songId);
  return streamProvider.legacyUrlList;
}

Future<Map<String, dynamic>> getStreamInfo(String songId, dynamic token,
    {String? cookies}) async {
  if (songId.substring(0, 4) == "MPED") {
    songId = songId.substring(4);
  }
  BackgroundIsolateBinaryMessenger.ensureInitialized(token);
  final streamProvider = await StreamProvider.fetch(songId, cookies: cookies);
  return streamProvider.streamingData;
}

Future<List<String>?> getSongUrlFromExplodeIsolate(
    String songId, RootIsolateToken token) async {
  BackgroundIsolateBinaryMessenger.ensureInitialized(token);
  return getSongUrlFromExplode(songId);
}

/// Obtiene la info del stream en un isolate; en web no hay isolates, así que
/// se ejecuta directamente.
Future<Map<String, dynamic>> fetchStreamInfo(String songId, {String? cookies}) {
  if (kIsWeb) {
    final id = songId.startsWith("MPED") ? songId.substring(4) : songId;
    return StreamProvider.fetch(id, cookies: cookies)
        .then((p) => p.streamingData);
  }
  final token = RootIsolateToken.instance!;
  return Isolate.run(() => getStreamInfo(songId, token, cookies: cookies));
}

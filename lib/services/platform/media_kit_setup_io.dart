import 'package:just_audio_media_kit/just_audio_media_kit.dart';

/// Configura el backend media_kit de just_audio (Windows y Linux).
void configureMediaKit() {
  JustAudioMediaKit.title = 'BeatzPro';
  JustAudioMediaKit.protocolWhitelist = const ['http', 'https', 'file'];
}

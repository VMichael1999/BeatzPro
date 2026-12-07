import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;

/// URL del proxy CORS (ver `proxy/`). Solo se usa en web.
const proxyBaseUrl =
    String.fromEnvironment('PROXY_URL', defaultValue: 'http://localhost:8787');

// Cabeceras que el navegador no permite fijar desde JavaScript.
const _forbidden = {
  'origin',
  'cookie',
  'user-agent',
  'accept-encoding',
  'content-encoding',
  'referer',
  'x-origin',
};

// Solo estos hosts necesitan el proxy; el resto (fuentes, imágenes) ya admite CORS.
const _proxiedHosts = [
  'youtube.com',
  'googlevideo.com',
  'googleapis.com',
  'lrclib.net'
];

bool _needsProxy(Uri uri) =>
    _proxiedHosts.any((h) => uri.host == h || uri.host.endsWith('.$h'));

/// Devuelve [url] enrutada por el proxy en web; en otras plataformas, igual.
///
/// Con [hls] la URL es una lista HLS de audio: el proxy la convierte en un
/// único stream AAC, porque Chrome no reproduce HLS por sí solo.
String proxiedUrl(String url, {bool hls = false}) {
  if (!kIsWeb || url.startsWith(proxyBaseUrl)) return url;
  return '$proxyBaseUrl/${hls ? 'audio' : ''}?url=${Uri.encodeComponent(url)}';
}

Map<String, String> _proxyHeaders(Map<String, String> headers) => {
      for (final e in headers.entries)
        if (_forbidden.contains(e.key.toLowerCase()))
          'x-proxy-${e.key.toLowerCase()}': e.value
        else
          e.key: e.value,
    };

/// Cliente http que enruta cada petición por el proxy (solo web).
class ProxyHttpClient extends http.BaseClient {
  ProxyHttpClient([http.Client? inner]) : _inner = inner ?? http.Client();
  final http.Client _inner;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (!_needsProxy(request.url)) return _inner.send(request);
    final bytes = await request.finalize().toBytes();
    final proxied =
        http.Request(request.method, Uri.parse(proxiedUrl('${request.url}')))
          ..headers.addAll(_proxyHeaders(request.headers))
          ..bodyBytes = bytes
          ..followRedirects = request.followRedirects
          ..maxRedirects = request.maxRedirects;
    return _inner.send(proxied);
  }
}

/// Interceptor de Dio que enruta las peticiones por el proxy (solo web).
class WebProxyInterceptor extends Interceptor {
  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    if (kIsWeb && _needsProxy(options.uri)) {
      final target = options.uri.toString();
      options.headers = _proxyHeaders(
          options.headers.map((k, v) => MapEntry(k, v.toString())));
      options.baseUrl = '';
      options.queryParameters = {};
      options.path = proxiedUrl(target);
    }
    handler.next(options);
  }
}

/// Crea un [Dio] que funciona también en web.
Dio createDio() => Dio()..interceptors.add(WebProxyInterceptor());

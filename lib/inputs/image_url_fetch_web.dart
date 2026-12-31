import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

const String _configuredProxyUrl = String.fromEnvironment('IMAGE_PROXY_URL');
const String _defaultDevProxyUrl = 'http://127.0.0.1:8797/fetch';

Future<Uint8List> fetchImageBytesFromUrl(
  Uri uri, {
  required int maxBytes,
}) async {
  if (uri.scheme != 'http' && uri.scheme != 'https') {
    throw const FormatException('Enter an http:// or https:// image URL.');
  }

  try {
    return await _fetchBytes(uri, maxBytes: maxBytes);
  } on FormatException {
    rethrow;
  } catch (directError) {
    final directDetail = directError.toString();
    if (directDetail.contains('AbortError')) {
      throw const FormatException('Timed out while loading the image.');
    }

    final proxyBase = _resolveProxyBase();
    if (proxyBase == null) {
      throw const FormatException(
        'Browser blocked reading this image (CORS). '
        'Try a CORS-enabled URL or upload it from Local file.',
      );
    }

    final proxyUri = proxyBase.replace(
      queryParameters: {...proxyBase.queryParameters, 'url': uri.toString()},
    );
    try {
      return await _fetchBytes(proxyUri, maxBytes: maxBytes, fromProxy: true);
    } on FormatException {
      rethrow;
    } catch (proxyError) {
      if (proxyError.toString().contains('AbortError')) {
        throw const FormatException('Timed out while loading the image.');
      }
      if (_isLocalhost) {
        throw const FormatException(
          'This image host blocks browser CORS requests, and the local image proxy is not running. '
          'Run `fvm dart run tool/image_proxy.dart` in the project folder and try again, or upload from Local file.',
        );
      }
      throw const FormatException(
        'Could not load this image through the proxy. Try downloading it and uploading from Local file.',
      );
    }
  }
}

bool get _isLocalhost {
  final host = Uri.base.host;
  return host == 'localhost' || host == '127.0.0.1' || host == '::1';
}

Uri? _resolveProxyBase() {
  if (_configuredProxyUrl.isNotEmpty) {
    final parsed = Uri.base.resolve(_configuredProxyUrl);
    if ((parsed.scheme == 'http' || parsed.scheme == 'https') &&
        parsed.host.isNotEmpty) {
      return parsed;
    }
  }
  if (_isLocalhost) {
    return Uri.parse(_defaultDevProxyUrl);
  }
  return null;
}

Future<Uint8List> _fetchBytes(
  Uri uri, {
  required int maxBytes,
  bool fromProxy = false,
}) async {
  final controller = web.AbortController();
  final timer = Timer(const Duration(seconds: 15), () => controller.abort());
  try {
    final response = await web.window
        .fetch(uri.toString().toJS, web.RequestInit(signal: controller.signal))
        .toDart;
    if (!response.ok) {
      if (fromProxy) {
        final message = (await response.text().toDart).toDart.trim();
        if (message.isNotEmpty && message.length <= 200) {
          throw FormatException(message);
        }
      }
      throw FormatException(
        'Server returned HTTP ${response.status}. Try a direct image URL.',
      );
    }
    final lengthHeader = response.headers.get('content-length');
    final declaredLength = lengthHeader == null
        ? null
        : int.tryParse(lengthHeader);
    if (declaredLength != null && declaredLength > maxBytes) {
      final limitMb = (maxBytes / (1024 * 1024)).round();
      throw FormatException('Image must be $limitMb MB or smaller.');
    }
    final buffer = await response.arrayBuffer().toDart;
    final bytes = buffer.toDart.asUint8List();
    if (bytes.isEmpty) {
      throw const FormatException('The URL returned an empty response.');
    }
    if (bytes.length > maxBytes) {
      final limitMb = (maxBytes / (1024 * 1024)).round();
      throw FormatException('Image must be $limitMb MB or smaller.');
    }
    return bytes;
  } finally {
    timer.cancel();
  }
}

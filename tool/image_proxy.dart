import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

const int _defaultPort = 8797;
const int _maxImageBytes = 50 * 1024 * 1024;
const int _maxRedirects = 5;

/// Local loopback proxy that lets Flutter Web download and embed PNG/JPEG
/// images from hosts that do not send `Access-Control-Allow-Origin` headers.
///
/// Usage:
///   fvm dart run tool/image_proxy.dart [--port=8797]
Future<void> main(List<String> args) async {
  var port = _defaultPort;
  for (final arg in args) {
    if (arg.startsWith('--port=')) {
      final parsed = int.tryParse(arg.substring('--port='.length));
      if (parsed == null || parsed <= 0 || parsed > 65535) {
        stderr.writeln('Invalid --port value: $arg');
        exitCode = 64;
        return;
      }
      port = parsed;
    }
  }

  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, port);
  stdout.writeln(
    'Cardmaker image proxy listening on http://127.0.0.1:$port/fetch?url=...',
  );
  stdout.writeln('Press Ctrl+C to stop.');

  await for (final request in server) {
    unawaited(_handleRequest(request));
  }
}

Future<void> _handleRequest(HttpRequest request) async {
  final origin = request.headers.value('origin');
  if (_isLoopbackOrigin(origin)) {
    request.response.headers
      ..set('Access-Control-Allow-Origin', origin!)
      ..set('Vary', 'Origin')
      ..set('Access-Control-Allow-Methods', 'GET, OPTIONS')
      ..set('Access-Control-Allow-Headers', 'Content-Type')
      ..set('Access-Control-Max-Age', '600');
  }

  if (request.method == 'OPTIONS') {
    request.response.statusCode = HttpStatus.noContent;
    await request.response.close();
    return;
  }

  if (request.method != 'GET' || request.uri.path != '/fetch') {
    await _sendError(
      request.response,
      HttpStatus.notFound,
      'Use GET /fetch?url=<https-image-url>',
    );
    return;
  }

  final rawUrl = request.uri.queryParameters['url']?.trim();
  if (rawUrl == null || rawUrl.isEmpty) {
    await _sendError(
      request.response,
      HttpStatus.badRequest,
      'Missing required url query parameter.',
    );
    return;
  }

  final target = Uri.tryParse(rawUrl);
  if (target == null ||
      (target.scheme != 'http' && target.scheme != 'https') ||
      target.host.isEmpty) {
    await _sendError(
      request.response,
      HttpStatus.badRequest,
      'Enter a valid http:// or https:// image URL.',
    );
    return;
  }

  try {
    final result = await _downloadSafeImage(target);
    request.response
      ..statusCode = HttpStatus.ok
      ..headers.contentType = ContentType.parse(result.contentType)
      ..headers.set(HttpHeaders.contentLengthHeader, result.bytes.length)
      ..headers.set(HttpHeaders.cacheControlHeader, 'no-store')
      ..add(result.bytes);
    await request.response.close();
  } on _ProxyException catch (error) {
    await _sendError(request.response, error.statusCode, error.message);
  } on TimeoutException {
    await _sendError(
      request.response,
      HttpStatus.gatewayTimeout,
      'Timed out while loading the image.',
    );
  } on SocketException {
    await _sendError(
      request.response,
      HttpStatus.badGateway,
      'Could not reach that image URL.',
    );
  } catch (_) {
    await _sendError(
      request.response,
      HttpStatus.badGateway,
      'Could not load an image from that URL.',
    );
  }
}

bool _isLoopbackOrigin(String? origin) {
  if (origin == null || origin.isEmpty) return false;
  final uri = Uri.tryParse(origin);
  if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) {
    return false;
  }
  return uri.host == 'localhost' ||
      uri.host == '127.0.0.1' ||
      uri.host == '::1';
}

Future<({Uint8List bytes, String contentType})> _downloadSafeImage(
  Uri initial,
) async {
  var current = initial;
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
  try {
    for (var hop = 0; hop <= _maxRedirects; hop++) {
      await _assertPublicHost(current.host);
      final request = await client
          .getUrl(current)
          .timeout(const Duration(seconds: 15));
      request.followRedirects = false;
      request.headers.set(
        HttpHeaders.acceptHeader,
        'image/png,image/jpeg,image/*;q=0.8',
      );
      final response = await request.close().timeout(
        const Duration(seconds: 15),
      );

      if (_isRedirect(response.statusCode)) {
        final location = response.headers.value(HttpHeaders.locationHeader);
        await response.drain<void>();
        if (location == null || location.isEmpty) {
          throw const _ProxyException(
            HttpStatus.badGateway,
            'Image host returned an empty redirect.',
          );
        }
        final next = current.resolve(location);
        if (next.scheme != 'http' && next.scheme != 'https') {
          throw const _ProxyException(
            HttpStatus.badRequest,
            'Redirected URL must use http:// or https://.',
          );
        }
        current = next;
        continue;
      }

      if (response.statusCode < 200 || response.statusCode >= 300) {
        await response.drain<void>();
        throw _ProxyException(
          HttpStatus.badGateway,
          'Server returned HTTP ${response.statusCode}. Try a direct image URL.',
        );
      }

      if (response.contentLength > _maxImageBytes) {
        await response.drain<void>();
        throw const _ProxyException(
          HttpStatus.requestEntityTooLarge,
          'Image must be 50 MB or smaller.',
        );
      }

      final builder = BytesBuilder(copy: false);
      await for (final chunk in response.timeout(const Duration(seconds: 20))) {
        builder.add(chunk);
        if (builder.length > _maxImageBytes) {
          throw const _ProxyException(
            HttpStatus.requestEntityTooLarge,
            'Image must be 50 MB or smaller.',
          );
        }
      }
      final bytes = builder.takeBytes();
      if (bytes.isEmpty) {
        throw const _ProxyException(
          HttpStatus.badGateway,
          'The URL returned an empty response.',
        );
      }
      final detectedType = _sniffImageMime(bytes);
      if (detectedType == null) {
        throw const _ProxyException(
          HttpStatus.unsupportedMediaType,
          'Choose a valid PNG or JPEG image URL.',
        );
      }
      return (bytes: bytes, contentType: detectedType);
    }
    throw const _ProxyException(
      HttpStatus.badGateway,
      'Too many redirects while loading the image.',
    );
  } finally {
    client.close(force: true);
  }
}

bool _isRedirect(int statusCode) =>
    statusCode == HttpStatus.movedPermanently ||
    statusCode == HttpStatus.found ||
    statusCode == HttpStatus.seeOther ||
    statusCode == HttpStatus.temporaryRedirect ||
    statusCode == HttpStatus.permanentRedirect;

Future<void> _assertPublicHost(String host) async {
  final lower = host.toLowerCase();
  if (lower == 'localhost' || lower.endsWith('.local')) {
    throw const _ProxyException(
      HttpStatus.forbidden,
      'Local or private network URLs are not allowed.',
    );
  }
  final parsedLiteral = InternetAddress.tryParse(host);
  final addresses = parsedLiteral != null
      ? [parsedLiteral]
      : await InternetAddress.lookup(host).timeout(const Duration(seconds: 10));
  if (addresses.isEmpty) {
    throw const _ProxyException(
      HttpStatus.badGateway,
      'Could not resolve that image host.',
    );
  }
  for (final address in addresses) {
    if (_isPrivateAddress(address)) {
      throw const _ProxyException(
        HttpStatus.forbidden,
        'Local or private network URLs are not allowed.',
      );
    }
  }
}

bool _isPrivateAddress(InternetAddress address) {
  final raw = address.rawAddress;
  if (address.type == InternetAddressType.IPv4 && raw.length == 4) {
    final a = raw[0];
    final b = raw[1];
    if (a == 0 || a == 10 || a == 127) return true;
    if (a == 169 && b == 254) return true;
    if (a == 172 && b >= 16 && b <= 31) return true;
    if (a == 192 && b == 168) return true;
    if (a == 100 && b >= 64 && b <= 127) return true;
    return false;
  }
  if (address.type == InternetAddressType.IPv6 && raw.length == 16) {
    final isLoopback = raw.take(15).every((byte) => byte == 0) && raw[15] == 1;
    final isUnspecified = raw.every((byte) => byte == 0);
    final isUniqueLocal = (raw[0] & 0xfe) == 0xfc;
    final isLinkLocal = raw[0] == 0xfe && (raw[1] & 0xc0) == 0x80;
    return isLoopback || isUnspecified || isUniqueLocal || isLinkLocal;
  }
  return true;
}

String? _sniffImageMime(Uint8List bytes) {
  if (bytes.length >= 8 &&
      bytes[0] == 0x89 &&
      bytes[1] == 0x50 &&
      bytes[2] == 0x4e &&
      bytes[3] == 0x47 &&
      bytes[4] == 0x0d &&
      bytes[5] == 0x0a &&
      bytes[6] == 0x1a &&
      bytes[7] == 0x0a) {
    return 'image/png';
  }
  if (bytes.length >= 3 &&
      bytes[0] == 0xff &&
      bytes[1] == 0xd8 &&
      bytes[2] == 0xff) {
    return 'image/jpeg';
  }
  return null;
}

Future<void> _sendError(
  HttpResponse response,
  int statusCode,
  String message,
) async {
  response
    ..statusCode = statusCode
    ..headers.contentType = ContentType.text
    ..write(message);
  await response.close();
}

class _ProxyException implements Exception {
  const _ProxyException(this.statusCode, this.message);

  final int statusCode;
  final String message;
}

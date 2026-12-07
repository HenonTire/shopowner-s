import 'dart:async' as async;
import 'dart:io';
import 'dart:math';

import 'package:http/http.dart' as http;
import 'package:shop_manager/core/errors/app_exception.dart';
import 'package:shop_manager/core/errors/error_mapper.dart';

class ApiRetry {
  const ApiRetry._();

  static const Duration requestTimeout = Duration(seconds: 20);

  static Future<void> waitForRetry(http.Response response, int attempt) async {
    final AppException mapped = ErrorMapper.fromHttpResponse(response);
    final Duration? retryAfter = mapped.retryAfter;
    if (retryAfter != null) {
      await Future<void>.delayed(retryAfter);
      return;
    }
    await _backoff(attempt);
  }

  static Future<void> waitBeforeRetry(int attempt) => _backoff(attempt);

  static Future<void> _backoff(int attempt) async {
    final int milliseconds =
        (300 * pow(2, attempt).toInt()) + Random().nextInt(150);
    await Future<void>.delayed(Duration(milliseconds: milliseconds));
  }
}

class ApiHttpClient extends http.BaseClient {
  ApiHttpClient(this._inner, {this.requestTimeout = ApiRetry.requestTimeout});

  final http.Client _inner;
  final Duration requestTimeout;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final bool canRetry = request.method.toUpperCase() == 'GET';
    final int maxAttempts = canRetry ? 3 : 1;
    for (int attempt = 0; attempt < maxAttempts; attempt++) {
      try {
        final http.BaseRequest outgoing = attempt == 0
            ? request
            : _cloneGet(request);
        final http.Response response = await (() async {
          final http.StreamedResponse streamed = await _inner.send(outgoing);
          return http.Response.fromStream(streamed);
        })().timeout(requestTimeout);
        if (canRetry &&
            (response.statusCode == 429 ||
                response.statusCode == 502 ||
                response.statusCode == 503 ||
                response.statusCode == 504) &&
            attempt < maxAttempts - 1) {
          await ApiRetry.waitForRetry(response, attempt);
          continue;
        }
        return _stream(response);
      } on async.TimeoutException catch (error) {
        if (canRetry && attempt < maxAttempts - 1) {
          await ApiRetry.waitBeforeRetry(attempt);
          continue;
        }
        throw ErrorMapper.fromObject(error);
      } on http.ClientException catch (error) {
        if (canRetry && attempt < maxAttempts - 1) {
          await ApiRetry.waitBeforeRetry(attempt);
          continue;
        }
        throw ErrorMapper.fromObject(error);
      } on SocketException catch (error) {
        if (canRetry && attempt < maxAttempts - 1) {
          await ApiRetry.waitBeforeRetry(attempt);
          continue;
        }
        throw ErrorMapper.fromObject(error);
      } on IOException catch (error) {
        if (canRetry && attempt < maxAttempts - 1) {
          await ApiRetry.waitBeforeRetry(attempt);
          continue;
        }
        throw ErrorMapper.fromObject(error);
      } catch (error) {
        if (error is AppException) rethrow;
        throw ErrorMapper.fromObject(error);
      }
    }
    throw const ServerException();
  }

  http.StreamedResponse _stream(http.Response response) {
    return http.StreamedResponse(
      Stream<List<int>>.value(response.bodyBytes),
      response.statusCode,
      contentLength: response.contentLength,
      request: response.request,
      headers: response.headers,
      isRedirect: response.isRedirect,
      persistentConnection: response.persistentConnection,
      reasonPhrase: response.reasonPhrase,
    );
  }

  http.Request _cloneGet(http.BaseRequest request) {
    return http.Request('GET', request.url)
      ..headers.addAll(request.headers)
      ..followRedirects = request.followRedirects
      ..maxRedirects = request.maxRedirects
      ..persistentConnection = request.persistentConnection;
  }

  @override
  void close() => _inner.close();
}

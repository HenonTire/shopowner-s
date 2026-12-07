import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';

/// Small development logger for request metadata. Callers provide fixed event
/// names and status codes only; request and response contents are never logged.
class AppDiagnostics {
  AppDiagnostics._();

  @visibleForTesting
  static void Function(String message)? testSink;

  static void apiResponse(String operation, int statusCode) {
    if (!kDebugMode) return;
    final String message = 'API $operation completed (HTTP $statusCode)';
    final sink = testSink;
    if (sink != null) {
      sink(message);
    } else {
      developer.log(message, name: 'shop_manager.network');
    }
  }

  static void apiFailure(String operation, Type errorType) {
    if (!kDebugMode) return;
    final String message = 'API $operation failed ($errorType)';
    final sink = testSink;
    if (sink != null) {
      sink(message);
    } else {
      developer.log(message, name: 'shop_manager.network');
    }
  }
}

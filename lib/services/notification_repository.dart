import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shop_manager/core/errors/app_exception.dart';
import 'package:shop_manager/core/errors/error_mapper.dart';
import 'package:shop_manager/core/errors/api_retry.dart';
import 'package:shop_manager/services/api_config.dart';
import 'package:shop_manager/services/auth_service.dart';

class NotificationSettings {
  const NotificationSettings({
    required this.pushEnabled,
    required this.emailEnabled,
  });

  final bool pushEnabled;
  final bool emailEnabled;

  factory NotificationSettings.fromJson(Map<String, dynamic> json) {
    return NotificationSettings(
      pushEnabled: json['push_enabled'] == true,
      emailEnabled: json['email_enabled'] == true,
    );
  }
}

class NotificationRepository {
  NotificationRepository({String? baseUrl, this.client})
    : baseUrl = ApiConfig.validateBaseUrl(baseUrl ?? ApiConfig.baseUrl);

  final String baseUrl;
  final http.Client? client;

  Uri _endpoint(String path) {
    final String normalized = baseUrl.endsWith('/')
        ? baseUrl.substring(0, baseUrl.length - 1)
        : baseUrl;
    return Uri.parse('$normalized$path');
  }

  Map<String, String> get _headers {
    final String? token = AuthSessionStore.token;
    return <String, String>{
      'Accept': 'application/json',
      'Content-Type': 'application/json',
      if (token != null) 'Authorization': 'Bearer $token',
    };
  }

  Future<NotificationSettings> fetchMyNotificationSettings() async {
    final http.Client activeClient = ApiHttpClient(client ?? http.Client());
    final Uri endpoint = _endpoint('/auth/notifications/me/');

    try {
      final http.Response response = await activeClient.get(
        endpoint,
        headers: _headers,
      );

      final Map<String, dynamic> body = _decodeBody(response.body);

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw ErrorMapper.fromHttpResponse(response);
      }

      return NotificationSettings.fromJson(body);
    } on AppException {
      rethrow;
    } catch (error) {
      throw ErrorMapper.fromObject(error);
    } finally {
      if (client == null) activeClient.close();
    }
  }

  Future<NotificationSettings> updateNotificationSettings({
    required bool pushEnabled,
    required bool emailEnabled,
  }) async {
    final http.Client activeClient = ApiHttpClient(client ?? http.Client());
    final Uri endpoint = _endpoint('/auth/notifications/me/');

    final Map<String, dynamic> payload = <String, dynamic>{
      'push_enabled': pushEnabled,
      'email_enabled': emailEnabled,
    };

    try {
      final http.Response response = await activeClient.patch(
        endpoint,
        headers: _headers,
        body: jsonEncode(payload),
      );

      final Map<String, dynamic> body = _decodeBody(response.body);

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw ErrorMapper.fromHttpResponse(response);
      }

      return NotificationSettings.fromJson(body);
    } on AppException {
      rethrow;
    } catch (error) {
      throw ErrorMapper.fromObject(error);
    } finally {
      if (client == null) activeClient.close();
    }
  }

  Map<String, dynamic> _decodeBody(String body) {
    if (body.trim().isEmpty) return <String, dynamic>{};
    final Object? decoded = ErrorMapper.decodeJson(body);
    return decoded is Map<String, dynamic> ? decoded : <String, dynamic>{};
  }
}

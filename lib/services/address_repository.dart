import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shop_manager/core/errors/api_retry.dart';
import 'package:shop_manager/services/api_config.dart';
import 'package:shop_manager/services/auth_service.dart';
import 'package:shop_manager/core/errors/app_exception.dart';
import 'package:shop_manager/core/errors/error_mapper.dart';

class AddressPair {
  const AddressPair({this.shipping, this.billing});
  final String? shipping;
  final String? billing;
}

class AddressRepository {
  AddressRepository({String? baseUrl, this.client})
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

  Future<AddressPair> fetchMyAddresses() async {
    final http.Client activeClient = ApiHttpClient(client ?? http.Client());
    final Uri endpoint = _endpoint('/auth/addresses/');

    try {
      final http.Response response = await activeClient.get(
        endpoint,
        headers: _headers,
      );

      final Map<String, dynamic> body = _decodeBody(response.body);

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw ErrorMapper.fromHttpResponse(response);
      }

      final String? shipping =
          (body['shipping'] as Map<String, dynamic>?)?['full_address']
              ?.toString();
      final String? billing =
          (body['billing'] as Map<String, dynamic>?)?['full_address']
              ?.toString();
      return AddressPair(shipping: shipping, billing: billing);
    } on AppException {
      rethrow;
    } catch (error) {
      throw ErrorMapper.fromObject(error);
    } finally {
      if (client == null) activeClient.close();
    }
  }

  /// type must be 'shipping' or 'billing' (lowercase).
  Future<String> updateAddress({
    required String type,
    required String fullAddress,
  }) async {
    final http.Client activeClient = ApiHttpClient(client ?? http.Client());
    final Uri endpoint = _endpoint('/auth/addresses/$type/');

    try {
      final http.Response response = await activeClient.put(
        endpoint,
        headers: _headers,
        body: jsonEncode(<String, String>{'full_address': fullAddress}),
      );

      final Map<String, dynamic> body = _decodeBody(response.body);

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw ErrorMapper.fromHttpResponse(response);
      }

      return body['full_address']?.toString() ?? fullAddress;
    } on AppException {
      rethrow;
    } catch (error) {
      throw ErrorMapper.fromObject(error);
    } finally {
      if (client == null) activeClient.close();
    }
  }

  Future<void> deleteAddress(String type) async {
    final http.Client activeClient = ApiHttpClient(client ?? http.Client());
    final Uri endpoint = _endpoint('/auth/addresses/$type/');

    try {
      final http.Response response = await activeClient.delete(
        endpoint,
        headers: _headers,
      );

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw ErrorMapper.fromHttpResponse(response);
      }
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

import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:shop_manager/core/errors/app_exception.dart';
import 'package:shop_manager/core/errors/error_mapper.dart';
import 'package:shop_manager/core/errors/api_retry.dart';
import 'package:shop_manager/models/shop.dart';
import 'package:shop_manager/services/api_config.dart';
import 'package:shop_manager/services/auth_service.dart';

class ShopTheme {
  const ShopTheme({
    required this.id,
    required this.name,
    required this.slug,
    required this.description,
    required this.version,
    required this.isActive,
    this.previewImage,
  });

  final int id;
  final String name;
  final String slug;
  final String description;
  final String version;
  final bool isActive;
  final String? previewImage;

  factory ShopTheme.fromJson(Map<String, dynamic> json) {
    return ShopTheme(
      id: json['id'] as int,
      name: json['name']?.toString() ?? '',
      slug: json['slug']?.toString() ?? '',
      description: json['description']?.toString() ?? '',
      version: json['version']?.toString() ?? '',
      isActive: json['is_active'] == true,
      previewImage: json['preview_image']?.toString(),
    );
  }
}

class ShopUpdateRequest {
  const ShopUpdateRequest({
    required this.name,
    required this.description,
    this.domain,
    this.themeId,
  });

  final String name;
  final String description;
  final String? domain;
  final int? themeId;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'name': name,
      'description': description,
      if (domain != null && domain!.isNotEmpty) 'domain': domain,
      if (themeId != null) 'theme_id': themeId,
    };
  }
}

class ThemeSettingsUpdateRequest {
  const ThemeSettingsUpdateRequest({
    required this.primaryColor,
    required this.secondaryColor,
    required this.fontFamily,
    this.logoBytes,
    this.logoFileName,
    this.bannerBytes,
    this.bannerFileName,
  });

  final String primaryColor;
  final String secondaryColor;
  final String fontFamily;
  final Uint8List? logoBytes;
  final String? logoFileName;
  final Uint8List? bannerBytes;
  final String? bannerFileName;
}

class ShopCreateRequest {
  const ShopCreateRequest({
    required this.name,
    required this.description,
    this.domain,
  });

  final String name;
  final String description;
  final String? domain;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'name': name,
      'description': description,
      if (domain != null && domain!.isNotEmpty) 'domain': domain,
    };
  }
}

abstract class ShopRepository {
  Future<Shop> fetchMyShop();
  Future<bool> hasShop();
  Future<Shop> updateShop(ShopUpdateRequest request);
  Future<void> updateThemeSettings(ThemeSettingsUpdateRequest request);
  Future<Shop> createShop(ShopCreateRequest request);
  Future<List<ShopTheme>> fetchThemes();
}

class BackendShopRepository implements ShopRepository {
  BackendShopRepository({String? baseUrl, this.client})
    : baseUrl = ApiConfig.validateBaseUrl(baseUrl ?? ApiConfig.baseUrl);

  final String baseUrl;
  final http.Client? client;

  Uri _endpoint(String path) {
    final String base = baseUrl.endsWith('/')
        ? baseUrl.substring(0, baseUrl.length - 1)
        : baseUrl;
    return Uri.parse('$base$path');
  }

  String _requireToken() {
    final String? token = AuthSessionStore.token;
    if (token == null) {
      throw const UnauthorizedException();
    }
    return token;
  }

  @override
  Future<List<ShopTheme>> fetchThemes() async {
    final http.Client activeClient = ApiHttpClient(client ?? http.Client());
    try {
      final String token = _requireToken();
      final http.Response response = await activeClient.get(
        _endpoint('/shops/themes/'),
        headers: <String, String>{
          'Accept': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );

      if (response.statusCode == 401) {
        throw const UnauthorizedException();
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw ErrorMapper.fromHttpResponse(response);
      }

      final Object? decoded = ErrorMapper.decodeJson(response.body);
      final List<dynamic> list = decoded is List
          ? decoded
          : (decoded as Map<String, dynamic>)['results'] as List<dynamic>? ??
                <dynamic>[];

      return list
          .map((dynamic e) => ShopTheme.fromJson(e as Map<String, dynamic>))
          .where((ShopTheme t) => t.isActive)
          .toList();
    } finally {
      if (client == null) activeClient.close();
    }
  }

  @override
  Future<Shop> fetchMyShop() async {
    final http.Client activeClient = ApiHttpClient(client ?? http.Client());
    try {
      final String token = _requireToken();
      final http.Response response = await activeClient.get(
        _endpoint('/shops/me/'),
        headers: <String, String>{
          'Accept': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );

      if (response.statusCode == 401) {
        throw const UnauthorizedException();
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw ErrorMapper.fromHttpResponse(response);
      }

      return Shop.fromJson(
        ErrorMapper.decodeJson(response.body) as Map<String, dynamic>,
      );
    } finally {
      if (client == null) activeClient.close();
    }
  }

  /// Checks whether the authenticated user has completed the required
  /// first step of shop onboarding. A 404/empty response means no shop;
  /// transport and server errors are allowed to propagate so callers fail closed.
  @override
  Future<bool> hasShop() async {
    final http.Client activeClient = ApiHttpClient(client ?? http.Client());
    try {
      final String token = _requireToken();
      final http.Response response = await activeClient.get(
        _endpoint('/shops/me/'),
        headers: <String, String>{
          'Accept': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );

      if (response.statusCode == 404 || response.statusCode == 204) {
        return false;
      }
      if (response.statusCode == 401) {
        throw const UnauthorizedException();
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw ErrorMapper.fromHttpResponse(response);
      }
      if (response.body.trim().isEmpty) return false;

      final Object? decoded = ErrorMapper.decodeJson(response.body);
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('Unexpected shop response.');
      }
      return (decoded['id']?.toString().trim().isNotEmpty ?? false);
    } finally {
      if (client == null) activeClient.close();
    }
  }

  @override
  Future<Shop> createShop(ShopCreateRequest request) async {
    final http.Client activeClient = ApiHttpClient(client ?? http.Client());
    try {
      final String token = _requireToken();
      final Uri endpoint = _endpoint('/shops/');

      final http.Response response = await activeClient.post(
        endpoint,
        headers: <String, String>{
          'Accept': 'application/json',
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode(request.toJson()),
      );

      if (response.statusCode == 401) {
        throw const UnauthorizedException();
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw ErrorMapper.fromHttpResponse(response);
      }

      return Shop.fromJson(
        ErrorMapper.decodeJson(response.body) as Map<String, dynamic>,
      );
    } finally {
      if (client == null) activeClient.close();
    }
  }

  @override
  Future<Shop> updateShop(ShopUpdateRequest request) async {
    final http.Client activeClient = ApiHttpClient(client ?? http.Client());
    try {
      final String token = _requireToken();
      final http.Response response = await activeClient.patch(
        _endpoint('/shops/me/'),
        headers: <String, String>{
          'Accept': 'application/json',
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode(request.toJson()),
      );

      if (response.statusCode == 401) {
        throw const UnauthorizedException();
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw ErrorMapper.fromHttpResponse(response);
      }

      return Shop.fromJson(
        ErrorMapper.decodeJson(response.body) as Map<String, dynamic>,
      );
    } finally {
      if (client == null) activeClient.close();
    }
  }

  @override
  Future<void> updateThemeSettings(ThemeSettingsUpdateRequest request) async {
    final http.Client activeClient = ApiHttpClient(client ?? http.Client());
    try {
      final String token = _requireToken();
      final Uri endpoint = _endpoint('/shops/theme-settings/');

      final http.MultipartRequest multipart = http.MultipartRequest(
        'PATCH',
        endpoint,
      );
      multipart.headers['Authorization'] = 'Bearer $token';
      multipart.headers['Accept'] = 'application/json';

      multipart.fields['primary_color'] = request.primaryColor;
      multipart.fields['secondary_color'] = request.secondaryColor;
      multipart.fields['font_family'] = request.fontFamily;

      if (request.logoBytes != null) {
        multipart.files.add(
          http.MultipartFile.fromBytes(
            'logo',
            request.logoBytes!,
            filename: request.logoFileName ?? 'logo.jpg',
          ),
        );
      }
      if (request.bannerBytes != null) {
        multipart.files.add(
          http.MultipartFile.fromBytes(
            'banner_image',
            request.bannerBytes!,
            filename: request.bannerFileName ?? 'banner.jpg',
          ),
        );
      }

      final http.StreamedResponse streamed = await activeClient.send(multipart);
      final http.Response response = await http.Response.fromStream(streamed);

      if (response.statusCode == 401) {
        throw const UnauthorizedException();
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw ErrorMapper.fromHttpResponse(response);
      }
    } finally {
      if (client == null) activeClient.close();
    }
  }
}

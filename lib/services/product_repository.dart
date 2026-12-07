import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:shop_manager/core/errors/app_exception.dart';
import 'package:shop_manager/core/errors/error_mapper.dart';
import 'package:shop_manager/core/errors/api_retry.dart';
import 'package:shop_manager/models/product.dart';
import 'package:shop_manager/services/api_config.dart';
import 'package:shop_manager/services/app_diagnostics.dart';
import 'package:shop_manager/services/auth_service.dart';

// ─── Variant ──────────────────────────────────────────────────────────────────

class ProductVariantRequest {
  const ProductVariantRequest({
    required this.variantName,
    required this.price,
    this.color,
    this.size,
  });

  final String variantName;
  final double price;
  final String? color;
  final String? size;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'variant_name': variantName,
      'price': price.toStringAsFixed(2),
      'attributes': <String, String>{
        if (color != null && color!.isNotEmpty) 'color': color!,
        if (size != null && size!.isNotEmpty) 'size': size!,
      },
    };
  }
}
// ─── Media ────────────────────────────────────────────────────────────────────

class ProductMediaRequest {
  const ProductMediaRequest({
    required this.bytes,
    required this.fileName,
    this.caption = '',
    this.isPrimary = false,
    this.order = 1,
  });

  final Uint8List bytes;
  final String fileName;
  final String caption;
  final bool isPrimary;
  final int order;
}

// ─── Main request ─────────────────────────────────────────────────────────────

class ProductCreateRequest {
  const ProductCreateRequest({
    required this.name,
    required this.price,
    required this.stock,
    this.description = '',
    this.category = 'General',
    this.weight,
    this.dimensions,
    this.tags = const <String>[],
    this.isActive = true,
    this.variants = const <ProductVariantRequest>[],
    this.media = const <ProductMediaRequest>[],
    // Legacy fields kept for backwards compat
    this.note = '',
    this.featured = false,
    this.trackInventory = true,
    this.discountPercent = 0,
    this.reorderLevel = 5,
    this.imageBytes,
    this.imageFileName,
  });

  final String name;
  final double price;
  final int stock;
  final String description;
  final String category;
  final double? weight;
  final String? dimensions;
  final List<String> tags;
  final bool isActive;
  final List<ProductVariantRequest> variants;
  final List<ProductMediaRequest> media;

  // Legacy
  final String note;
  final bool featured;
  final bool trackInventory;
  final double discountPercent;
  final int reorderLevel;
  final List<int>? imageBytes;
  final String? imageFileName;

  /// JSON body — used when there are NO media files to upload
  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'name': name,
      'description': description.isNotEmpty ? description : note,
      'price': price.toStringAsFixed(2),
      'stock': stock,
      'category': category,
      if (weight != null) 'weight': weight.toString(),
      if (dimensions != null && dimensions!.isNotEmpty)
        'dimensions': dimensions,
      'tags': tags,
      'is_active': isActive,
      'variants': variants
          .map((ProductVariantRequest v) => v.toJson())
          .toList(),
    };
  }
}

// ─── Abstract repo ────────────────────────────────────────────────────────────

abstract class ProductRepository {
  Future<List<Product>> fetchProducts();
  Future<Product> createProduct(ProductCreateRequest request);
  Future<void> deleteProduct(String productId);
  Future<Product> updateProduct(String productId, ProductCreateRequest request);
  Future<Product> restockProduct(
    String productId, {
    String? variantId,
    required int quantity,
    String reason,
  });
  Future<List<Product>> fetchSupplierProducts(String supplierId);
  Future<Map<String, dynamic>> importSupplierProduct(
    String productId, {
    double? price,
  });
}

// ─── Mock repo ────────────────────────────────────────────────────────────────

// class MockProductRepository implements ProductRepository {
//   const MockProductRepository();

//   @override
//   @override
//   Future<void> deleteProduct(String productId) async {
//     await Future<void>.delayed(const Duration(milliseconds: 300));
//   }
//   Future<List<Product>> fetchProducts() async {
//     await Future<void>.delayed(const Duration(milliseconds: 450));
//     return <Product>[];
//   }
//  @override
// Future<Product> restockProduct(
//   String productId, {
//   String? variantId,
//   required int quantity,
//   String reason = 'Restock',
// }) async {
//   await Future<void>.delayed(const Duration(milliseconds: 300));
//   return Product(id: productId, name: 'Mock', imageUrl: '', price: 0, stock: quantity);
// }
//  @override
//   Future<Product> updateProduct(String productId, ProductCreateRequest request) async {
//     await Future<void>.delayed(const Duration(milliseconds: 400));
//     return Product(
//       id: productId,
//       name: request.name,
//       imageUrl: '',
//       price: request.price,
//       stock: request.stock,
//     );
//   }
//   @override
//   Future<Product> createProduct(ProductCreateRequest request) async {
//     await Future<void>.delayed(const Duration(milliseconds: 450));
//     return Product(
//       id: 'mock-${DateTime.now().millisecondsSinceEpoch}',
//       name: request.name,
//       imageUrl: 'https://images.unsplash.com/photo-1561059491-e7a106cc33f2?auto=format&fit=crop&w=400&q=80',
//       price: request.price,
//       stock: request.stock,
//     );
//   }
// }

// ─── Backend repo ─────────────────────────────────────────────────────────────

class BackendProductRepository implements ProductRepository {
  BackendProductRepository({String? baseUrl, this.client})
    : baseUrl = ApiConfig.validateBaseUrl(baseUrl ?? ApiConfig.baseUrl);

  final String baseUrl;
  final http.Client? client;
  @override
  Future<Product> restockProduct(
    String productId, {
    String? variantId,
    required int quantity,
    String reason = 'Restock',
  }) async {
    final http.Client activeClient = ApiHttpClient(client ?? http.Client());
    try {
      final String? token = AuthSessionStore.token;
      if (token == null) throw const UnauthorizedException();

      final Uri endpoint = _endpoint('/inventory/products/$productId/restock/');
      final Map<String, dynamic> body = <String, dynamic>{
        'quantity': quantity,
        if (variantId != null) 'variant_id': variantId,
        'reason': reason,
      };

      final http.Response response = await activeClient.post(
        endpoint,
        headers: <String, String>{
          'Accept': 'application/json',
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode(body),
      );

      if (response.statusCode == 401) throw const UnauthorizedException();
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw ErrorMapper.fromHttpResponse(response);
      }

      return _productFromJson(
        ErrorMapper.decodeJson(response.body) as Map<String, dynamic>,
      );
    } catch (error) {
      AppDiagnostics.apiFailure('product request', error.runtimeType);
      throw ErrorMapper.fromObject(error);
    } finally {
      if (client == null) activeClient.close();
    }
  }

  @override
  Future<List<Product>> fetchSupplierProducts(String supplierId) async {
    final http.Client activeClient = ApiHttpClient(client ?? http.Client());
    try {
      final String? token = AuthSessionStore.token;
      if (token == null) throw const UnauthorizedException();

      final Uri endpoint = _endpoint(
        '/catalog/suppliers/$supplierId/products/',
      );
      final http.Response response = await activeClient.get(
        endpoint,
        headers: <String, String>{
          'Accept': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );

      if (response.statusCode == 401) throw const UnauthorizedException();
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw ErrorMapper.fromHttpResponse(response);
      }

      final dynamic decoded = ErrorMapper.decodeJson(response.body);
      final List<dynamic> results = decoded is Map<String, dynamic>
          ? (decoded['results'] ?? [])
          : (decoded is List ? decoded : []);

      return results
          .whereType<Map<String, dynamic>>()
          .map(_productFromJson)
          .toList();
    } finally {
      if (client == null) activeClient.close();
    }
  }

  @override
  Future<Map<String, dynamic>> importSupplierProduct(
    String productId, {
    double? price,
  }) async {
    final http.Client activeClient = ApiHttpClient(client ?? http.Client());
    try {
      final String? token = AuthSessionStore.token;
      if (token == null) throw const UnauthorizedException();

      final Uri endpoint = _endpoint('/catalog/products/$productId/import/');
      final Map<String, dynamic> body = <String, dynamic>{
        if (price != null) 'price': price.toStringAsFixed(2),
      };

      final http.Response response = await activeClient.post(
        endpoint,
        headers: <String, String>{
          'Accept': 'application/json',
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode(body),
      );

      if (response.statusCode == 401) throw const UnauthorizedException();
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw ErrorMapper.fromHttpResponse(response);
      }

      return ErrorMapper.decodeJson(response.body) as Map<String, dynamic>;
    } finally {
      if (client == null) activeClient.close();
    }
  }

  @override
  Future<List<Product>> fetchProducts() async {
    final http.Client activeClient = ApiHttpClient(client ?? http.Client());
    try {
      final String? token = AuthSessionStore.token;
      if (token == null) throw const UnauthorizedException();

      final Uri endpoint = _endpoint('/catalog/products/mine/');

      final http.Response response = await activeClient.get(
        endpoint,
        headers: <String, String>{
          'Accept': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );

      if (response.statusCode == 401) throw const UnauthorizedException();
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw ErrorMapper.fromHttpResponse(response);
      }

      final dynamic decoded = ErrorMapper.decodeJson(response.body);
      List<dynamic> results;
      if (decoded is Map<String, dynamic>) {
        results = decoded['results'] ?? [];
      } else if (decoded is List) {
        results = decoded;
      } else {
        results = [];
      }

      final List<Product> products = results
          .whereType<Map<String, dynamic>>()
          .map(_productFromJson)
          .toList();

      return products;
    } catch (error) {
      AppDiagnostics.apiFailure('product request', error.runtimeType);
      throw ErrorMapper.fromObject(error);
    } finally {
      if (client == null) activeClient.close();
    }
  }

  @override
  Future<void> deleteProduct(String productId) async {
    final http.Client activeClient = ApiHttpClient(client ?? http.Client());
    try {
      final String? token = AuthSessionStore.token;
      if (token == null) throw const UnauthorizedException();

      final Uri endpoint = _endpoint('/catalog/products/$productId/');

      final http.Response response = await activeClient.delete(
        endpoint,
        headers: <String, String>{
          'Accept': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );

      if (response.statusCode == 401) throw const UnauthorizedException();
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw ErrorMapper.fromHttpResponse(response);
      }
    } catch (error) {
      AppDiagnostics.apiFailure('product request', error.runtimeType);
      throw ErrorMapper.fromObject(error);
    } finally {
      if (client == null) activeClient.close();
    }
  }

  @override
  @override
  Future<Product> createProduct(ProductCreateRequest request) async {
    final http.Client activeClient = ApiHttpClient(client ?? http.Client());
    try {
      final String? token = AuthSessionStore.token;
      if (token == null) throw const UnauthorizedException();

      final Uri endpoint = _endpoint('/catalog/products/');

      // ── Step 1: create the product as plain JSON (no files) ──────────────────
      final String jsonBody = jsonEncode(request.toJson());

      final http.Response response = await activeClient.post(
        endpoint,
        headers: <String, String>{
          'Accept': 'application/json',
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonBody,
      );

      if (response.statusCode == 401) throw const UnauthorizedException();
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw ErrorMapper.fromHttpResponse(response);
      }

      final Map<String, dynamic> data = ErrorMapper.decodeJson(response.body);
      final String productId = data['id'].toString();

      // ── Step 2: upload each media file separately ─────────────────────────────
      final List<ProductMediaRequest> mediaToUpload = request.media.isNotEmpty
          ? request.media
          : (request.imageBytes != null
                ? <ProductMediaRequest>[
                    ProductMediaRequest(
                      bytes: request.imageBytes is Uint8List
                          ? request.imageBytes! as Uint8List
                          : Uint8List.fromList(request.imageBytes!),
                      fileName: request.imageFileName ?? 'image.jpg',
                      isPrimary: true,
                    ),
                  ]
                : const <ProductMediaRequest>[]);

      final List<Map<String, dynamic>> uploadedMedia = <Map<String, dynamic>>[];
      final List<String> mediaErrors = <String>[];

      for (final ProductMediaRequest m in mediaToUpload) {
        try {
          final Uri mediaEndpoint = _endpoint(
            '/catalog/products/$productId/media/',
          );
          final http.MultipartRequest mediaRequest = http.MultipartRequest(
            'POST',
            mediaEndpoint,
          );

          mediaRequest.headers['Authorization'] = 'Bearer $token';
          mediaRequest.headers['Accept'] = 'application/json';

          mediaRequest.fields['media_type'] = 'IMAGE';
          mediaRequest.fields['caption'] = m.caption;
          mediaRequest.fields['is_primary'] = m.isPrimary.toString();
          mediaRequest.fields['order'] = m.order.toString();

          mediaRequest.files.add(
            http.MultipartFile.fromBytes('file', m.bytes, filename: m.fileName),
          );

          final http.StreamedResponse mediaStreamed = await activeClient.send(
            mediaRequest,
          );
          final http.Response mediaResponse = await http.Response.fromStream(
            mediaStreamed,
          );

          if (mediaResponse.statusCode >= 200 &&
              mediaResponse.statusCode < 300) {
            uploadedMedia.add(
              ErrorMapper.decodeJson(mediaResponse.body)
                  as Map<String, dynamic>,
            );
          } else {
            mediaErrors.add('${m.fileName}: ${mediaResponse.statusCode}');
          }
        } catch (error) {
          AppDiagnostics.apiFailure('product media upload', error.runtimeType);
          // Product creation remains usable when optional media upload fails.
          mediaErrors.add('${m.fileName}: ${error.runtimeType}');
        }
      }

      if (mediaErrors.isNotEmpty) {
        AppDiagnostics.apiFailure('product media upload', StateError);
      }

      // Merge uploaded media into the product JSON so Product.fromJson picks up imageUrl
      data['media'] = uploadedMedia;

      return _productFromJson(data);
    } catch (error) {
      AppDiagnostics.apiFailure('product request', error.runtimeType);
      throw ErrorMapper.fromObject(error);
    } finally {
      if (client == null) activeClient.close();
    }
  }

  @override
  Future<Product> updateProduct(
    String productId,
    ProductCreateRequest request,
  ) async {
    final http.Client activeClient = ApiHttpClient(client ?? http.Client());
    try {
      final String? token = AuthSessionStore.token;
      if (token == null) throw const UnauthorizedException();

      final Uri endpoint = _endpoint('/catalog/products/$productId/');

      final String jsonBody = jsonEncode(request.toJson());

      final http.Response response = await activeClient.patch(
        endpoint,
        headers: <String, String>{
          'Accept': 'application/json',
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonBody,
      );

      if (response.statusCode == 401) throw const UnauthorizedException();
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw ErrorMapper.fromHttpResponse(response);
      }

      final Map<String, dynamic> data = ErrorMapper.decodeJson(response.body);

      // Upload any newly added media files.
      final List<Map<String, dynamic>> uploadedMedia = <Map<String, dynamic>>[];
      for (final ProductMediaRequest m in request.media) {
        try {
          final Uri mediaEndpoint = _endpoint(
            '/catalog/products/$productId/media/',
          );
          final http.MultipartRequest mediaRequest = http.MultipartRequest(
            'POST',
            mediaEndpoint,
          );
          mediaRequest.headers['Authorization'] = 'Bearer $token';
          mediaRequest.headers['Accept'] = 'application/json';
          mediaRequest.fields['media_type'] = 'IMAGE';
          mediaRequest.fields['caption'] = m.caption;
          mediaRequest.fields['is_primary'] = m.isPrimary.toString();
          mediaRequest.fields['order'] = m.order.toString();
          mediaRequest.files.add(
            http.MultipartFile.fromBytes('file', m.bytes, filename: m.fileName),
          );

          final http.StreamedResponse mediaStreamed = await activeClient.send(
            mediaRequest,
          );
          final http.Response mediaResponse = await http.Response.fromStream(
            mediaStreamed,
          );

          if (mediaResponse.statusCode >= 200 &&
              mediaResponse.statusCode < 300) {
            uploadedMedia.add(
              ErrorMapper.decodeJson(mediaResponse.body)
                  as Map<String, dynamic>,
            );
          }
        } catch (error) {
          AppDiagnostics.apiFailure('product media upload', error.runtimeType);
          // Existing product data is preserved when optional media upload fails.
        }
      }

      // Combine untouched existing media (already in `data['media']` from backend)
      // with any newly uploaded media.
      final List<dynamic> existingMedia =
          (data['media'] as List<dynamic>?) ?? <dynamic>[];
      data['media'] = <dynamic>[...existingMedia, ...uploadedMedia];

      return _productFromJson(data);
    } catch (error) {
      AppDiagnostics.apiFailure('product request', error.runtimeType);
      throw ErrorMapper.fromObject(error);
    } finally {
      if (client == null) activeClient.close();
    }
  }

  Uri _endpoint(String path) {
    final String base = baseUrl.endsWith('/')
        ? baseUrl.substring(0, baseUrl.length - 1)
        : baseUrl;
    return Uri.parse('$base$path');
  }

  Product _productFromJson(Map<String, dynamic> json) {
    return Product.fromJson(json);
  }
}

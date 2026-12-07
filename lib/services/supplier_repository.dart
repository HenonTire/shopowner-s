import 'package:http/http.dart' as http;
import 'package:shop_manager/core/errors/app_exception.dart';
import 'package:shop_manager/core/errors/error_mapper.dart';
import 'package:shop_manager/core/errors/api_retry.dart';
import 'package:shop_manager/models/supplier_models.dart';
import 'package:shop_manager/services/api_config.dart';
import 'package:shop_manager/services/auth_service.dart';

abstract class SupplierRepository {
  Future<SupplierDashboardData> fetchDashboard();
}

class BackendSupplierRepository implements SupplierRepository {
  BackendSupplierRepository({String? baseUrl, this.client})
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
    if (token == null) throw const UnauthorizedException();
    return token;
  }

  @override
  Future<SupplierDashboardData> fetchDashboard() async {
    final http.Client activeClient = ApiHttpClient(client ?? http.Client());
    try {
      final String token = _requireToken();
      final http.Response response = await activeClient.get(
        _endpoint('/procurement/dashboard/'),
        headers: <String, String>{
          'Accept': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );

      if (response.statusCode == 401) throw const UnauthorizedException();
      if (response.statusCode == 403) throw const ForbiddenException();
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw ErrorMapper.fromHttpResponse(response);
      }

      return SupplierDashboardData.fromJson(
        ErrorMapper.decodeJson(response.body) as Map<String, dynamic>,
      );
    } on AppException {
      rethrow;
    } catch (error) {
      throw ErrorMapper.fromObject(error);
    } finally {
      if (client == null) activeClient.close();
    }
  }
}

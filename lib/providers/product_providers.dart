import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shop_manager/models/product.dart';
import 'package:shop_manager/services/product_repository.dart';

final productRepositoryProvider = Provider<ProductRepository>((Ref ref) {
  return BackendProductRepository();
});

final productsProvider = FutureProvider<List<Product>>((Ref ref) async {
  final ProductRepository repository = ref.watch(productRepositoryProvider);
  return repository.fetchProducts();
});

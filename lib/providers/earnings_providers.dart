import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shop_manager/config/environment.dart';
import 'package:shop_manager/models/earnings.dart';
import 'package:shop_manager/services/earnings_repository.dart';

final earningsRepositoryProvider = Provider<EarningsRepository>((Ref ref) {
  if (Environment.useMockEarnings) {
    return const MockEarningsRepository();
  }

  final BackendEarningsRepository backend = BackendEarningsRepository();
  if (Environment.isProduction) return backend;

  return FallbackEarningsRepository(
    primary: backend,
    fallback: const MockEarningsRepository(),
  );
});

final earningsQueryProvider = StateProvider<EarningsQuery>((Ref ref) {
  return const EarningsQuery();
});

final earningsDashboardProvider = FutureProvider<EarningsDashboard>((
  Ref ref,
) async {
  final EarningsRepository repository = ref.watch(earningsRepositoryProvider);
  final EarningsQuery query = ref.watch(earningsQueryProvider);
  return repository.fetchDashboard(query: query);
});

final payoutsProvider = FutureProvider<PaginatedPayouts>((Ref ref) async {
  final EarningsRepository repository = ref.watch(earningsRepositoryProvider);
  return repository.fetchPayouts();
});

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shop_manager/models/marketer_models.dart';
import 'package:shop_manager/services/marketer_repository.dart';

final marketerRepositoryProvider = Provider<MarketerRepository>((Ref ref) {
  return BackendMarketerRepository();
});

final marketerOverviewProvider = FutureProvider<MarketerOverviewData>((
  Ref ref,
) async {
  final MarketerRepository repository = ref.watch(marketerRepositoryProvider);
  return repository.fetchOverview();
});

final marketerChatMessagesProvider =
    FutureProvider.family<List<MarketerChatMessage>, String>((
      Ref ref,
      String marketerId,
    ) async {
      final MarketerRepository repository = ref.watch(
        marketerRepositoryProvider,
      );
      return repository.fetchMessages(marketerId: marketerId);
    });

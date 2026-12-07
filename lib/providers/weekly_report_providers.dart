import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shop_manager/models/weekly_report.dart';
import 'package:shop_manager/services/weekly_report_repository.dart';

final weeklyReportRepositoryProvider = Provider<WeeklyReportRepository>((
  Ref ref,
) {
  return BackendWeeklyReportRepository();
});

final weeklyReportProvider = FutureProvider<WeeklyReport>((Ref ref) async {
  final WeeklyReportRepository repository = ref.watch(
    weeklyReportRepositoryProvider,
  );
  return repository.fetchWeeklyReport();
});

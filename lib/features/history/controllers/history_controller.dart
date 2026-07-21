import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../vehicles/repository/vehicle_repository.dart';
import '../models/scan_log_model.dart';
import '../../../core/database/database_helper.dart';

final historyControllerProvider = StateNotifierProvider<HistoryController, AsyncValue<List<ScanLog>>>((ref) {
  return HistoryController(ref.read(vehicleRepositoryProvider));
});

class HistoryController extends StateNotifier<AsyncValue<List<ScanLog>>> {
  final VehicleRepository _repository;

  HistoryController(this._repository) : super(const AsyncValue.loading()) {
    loadLogs();
  }

  Future<void> loadLogs() async {
    try {
      state = const AsyncValue.loading();
      final logs = await _repository.getScanLogs();
      state = AsyncValue.data(logs);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  Future<void> clearHistory() async {
    try {
      await DatabaseHelper.instance.clearHistory();
      await loadLogs();
    } catch (e) {
      // Handle error quietly
    }
  }
}

import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/vehicle_model.dart';
import '../repository/vehicle_repository.dart';

final vehicleControllerProvider = StateNotifierProvider<VehicleController, AsyncValue<List<Vehicle>>>((ref) {
  return VehicleController(ref.read(vehicleRepositoryProvider));
});

class VehicleController extends StateNotifier<AsyncValue<List<Vehicle>>> {
  final VehicleRepository _repository;

  VehicleController(this._repository) : super(const AsyncValue.loading()) {
    loadVehicles();
  }

  Future<void> loadVehicles() async {
    try {
      state = const AsyncValue.loading();
      final vehicles = await _repository.getVehicles();
      state = AsyncValue.data(vehicles);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  Future<bool> addVehicle(Vehicle vehicle) async {
    try {
      await _repository.insertVehicle(vehicle);
      await loadVehicles();
      return true;
    } catch (e) {
      return false;
    }
  }

  Future<int> importVehiclesBatch(List<Vehicle> vehicles) async {
    try {
      if (vehicles.isEmpty) return 0;
      await _repository.insertVehiclesBatch(vehicles);
      await loadVehicles();
      return vehicles.length;
    } catch (e) {
      return 0;
    }
  }

  Future<void> removeVehicle(int id) async {
    try {
      await _repository.deleteVehicle(id);
      await loadVehicles();
    } catch (e) {
      // Handle error quietly
    }
  }
}

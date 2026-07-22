import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../controllers/vehicle_controller.dart';
import 'add_vehicle_screen.dart';
import 'edit_vehicle_screen.dart';
import '../../import/import_service.dart';

class VehiclesScreen extends ConsumerStatefulWidget {
  const VehiclesScreen({Key? key}) : super(key: key);

  @override
  ConsumerState<VehiclesScreen> createState() => _VehiclesScreenState();
}

class _VehiclesScreenState extends ConsumerState<VehiclesScreen> {
  final ImportService _importService = ImportService();
  bool _isImporting = false;

  void _handleImport() async {
    setState(() => _isImporting = true);
    final vehicles = await _importService.pickAndParseFile();
    
    if (vehicles != null && vehicles.isNotEmpty) {
      final count = await ref.read(vehicleControllerProvider.notifier).importVehiclesBatch(vehicles);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Successfully imported $count vehicles!')),
        );
      }
    } else if (vehicles != null && vehicles.isEmpty && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No valid vehicles found in file.')),
      );
    }
    
    if (mounted) setState(() => _isImporting = false);
  }

  IconData _getVehicleIcon(String? type) {
    if (type == null) return Icons.directions_car;
    final lower = type.toLowerCase();
    if (lower.contains('bike') || lower.contains('2-wheeler') || lower.contains('scooter') || lower.contains('motorcycle')) {
      return Icons.motorcycle;
    } else if (lower.contains('bus')) {
      return Icons.directions_bus;
    } else if (lower.contains('truck')) {
      return Icons.local_shipping;
    } else if (lower.contains('van')) {
      return Icons.airport_shuttle;
    } else {
      return Icons.directions_car;
    }
  }

  @override
  Widget build(BuildContext context) {
    final vehicleState = ref.watch(vehicleControllerProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Vehicle Database'),
        actions: [
          _isImporting 
            ? const Padding(
                padding: EdgeInsets.all(16.0),
                child: SizedBox(
                  width: 20, 
                  height: 20, 
                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)
                ),
              )
            : IconButton(
                icon: const Icon(Icons.file_upload),
                tooltip: 'Import from Excel/CSV',
                onPressed: _handleImport,
              ),
        ],
      ),
      body: vehicleState.when(
        data: (vehicles) {
          if (vehicles.isEmpty) {
            return const Center(child: Text('No vehicles registered.'));
          }
          return ListView.builder(
            itemCount: vehicles.length,
            itemBuilder: (context, index) {
              final vehicle = vehicles[index];
              return ListTile(
                leading: Icon(_getVehicleIcon(vehicle.vehicleType)),
                title: Text(vehicle.vehicleNumber, style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text('${vehicle.ownerName ?? "Unknown"} • ${vehicle.vehicleType ?? "4-Wheeler"}'),
                trailing: Text(
                  vehicle.status,
                  style: TextStyle(
                    color: vehicle.status.toLowerCase() == 'active' ? Colors.green : Colors.grey,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => EditVehicleScreen(vehicle: vehicle),
                    ),
                  );
                },
                onLongPress: () {
                  // Option to delete
                  showDialog(
                    context: context,
                    builder: (context) => AlertDialog(
                      title: const Text('Delete Vehicle'),
                      content: Text('Remove ${vehicle.vehicleNumber} from database?'),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(context),
                          child: const Text('Cancel'),
                        ),
                        TextButton(
                          onPressed: () {
                            ref.read(vehicleControllerProvider.notifier).removeVehicle(vehicle.id!);
                            Navigator.pop(context);
                          },
                          child: const Text('Delete', style: TextStyle(color: Colors.red)),
                        ),
                      ],
                    ),
                  );
                },
              );
            },
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, stack) => Center(child: Text('Error: $err')),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const AddVehicleScreen()),
          );
        },
        child: const Icon(Icons.add),
      ),
    );
  }
}

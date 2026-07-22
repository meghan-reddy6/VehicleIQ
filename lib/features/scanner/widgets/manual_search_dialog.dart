import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../vehicles/repository/vehicle_repository.dart';
import '../../vehicles/models/vehicle_model.dart';
import '../controllers/scanner_controller.dart';

class ManualSearchDialog extends ConsumerStatefulWidget {
  const ManualSearchDialog({Key? key}) : super(key: key);

  @override
  ConsumerState<ManualSearchDialog> createState() => _ManualSearchDialogState();
}

class _ManualSearchDialogState extends ConsumerState<ManualSearchDialog> {
  final TextEditingController _controller = TextEditingController();
  List<Vehicle> _suggestions = [];
  bool _isLoading = false;

  Future<void> _search(String query) async {
    if (query.length < 2) {
      setState(() => _suggestions = []);
      return;
    }
    setState(() => _isLoading = true);
    
    final repo = ref.read(vehicleRepositoryProvider);
    final allVehicles = await repo.getVehicles();
    
    final matches = allVehicles.where((v) => 
      v.vehicleNumber.toUpperCase().contains(query.toUpperCase())
    ).take(5).toList();
    
    setState(() {
      _suggestions = matches;
      _isLoading = false;
    });
  }

  void _submit(String plateNumber) {
    if (plateNumber.isEmpty) return;
    Navigator.pop(context);
    // Simulate AI scan completion with manual text
    ref.read(scannerControllerProvider.notifier).verifyManualEntry(plateNumber.toUpperCase());
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(20.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Manual Search',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _controller,
                textCapitalization: TextCapitalization.characters,
                decoration: InputDecoration(
                  labelText: 'Enter Vehicle Number',
                  border: const OutlineInputBorder(),
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.search),
                    onPressed: () => _submit(_controller.text),
                  ),
                ),
                onChanged: _search,
                onSubmitted: _submit,
              ),
              const SizedBox(height: 16),
              if (_isLoading)
                const Center(child: CircularProgressIndicator())
              else if (_suggestions.isNotEmpty)
                ListView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: _suggestions.length,
                  itemBuilder: (context, index) {
                    final vehicle = _suggestions[index];
                    return ListTile(
                      leading: const Icon(Icons.directions_car),
                      title: Text(vehicle.vehicleNumber, style: const TextStyle(fontWeight: FontWeight.bold)),
                      subtitle: Text(vehicle.ownerName ?? 'Unknown Owner'),
                      onTap: () => _submit(vehicle.vehicleNumber),
                    );
                  },
                )
              else if (_controller.text.length >= 2)
                const Padding(
                  padding: EdgeInsets.all(8.0),
                  child: Text('No matching vehicles found in database.', textAlign: TextAlign.center, style: TextStyle(color: Colors.red)),
                ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

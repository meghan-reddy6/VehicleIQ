import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/vehicle_model.dart';
import '../controllers/vehicle_controller.dart';
import '../repository/vehicle_repository.dart';

class EditVehicleScreen extends ConsumerStatefulWidget {
  final Vehicle vehicle;

  const EditVehicleScreen({Key? key, required this.vehicle}) : super(key: key);

  @override
  ConsumerState<EditVehicleScreen> createState() => _EditVehicleScreenState();
}

class _EditVehicleScreenState extends ConsumerState<EditVehicleScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _numberController;
  late final TextEditingController _ownerController;
  late final TextEditingController _empIdController;
  late final TextEditingController _phoneController;
  late String _selectedVehicleType;

  final List<String> _vehicleTypes = ['2-Wheeler', '3-Wheeler', '4-Wheeler', 'Truck', 'Other'];

  @override
  void initState() {
    super.initState();
    _numberController = TextEditingController(text: widget.vehicle.vehicleNumber);
    _ownerController = TextEditingController(text: widget.vehicle.ownerName);
    _empIdController = TextEditingController(text: widget.vehicle.employeeId);
    _phoneController = TextEditingController(text: widget.vehicle.phoneNumber);
    
    // Ensure the vehicle type from db is valid, otherwise default
    if (widget.vehicle.vehicleType != null && _vehicleTypes.contains(widget.vehicle.vehicleType)) {
      _selectedVehicleType = widget.vehicle.vehicleType!;
    } else {
      _selectedVehicleType = '4-Wheeler';
    }
  }

  @override
  void dispose() {
    _numberController.dispose();
    _ownerController.dispose();
    _empIdController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Edit Vehicle'),
      ),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Form(
          key: _formKey,
          child: Column(
            children: [
              TextFormField(
                controller: _numberController,
                decoration: const InputDecoration(labelText: 'Vehicle Number (e.g. AP39AB1234)'),
                textCapitalization: TextCapitalization.characters,
                validator: (val) => val == null || val.isEmpty ? 'Required' : null,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _ownerController,
                decoration: const InputDecoration(labelText: 'Owner Name'),
                validator: (val) => val == null || val.isEmpty ? 'Required' : null,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _empIdController,
                decoration: const InputDecoration(labelText: 'Employee ID'),
                validator: (val) => val == null || val.isEmpty ? 'Required' : null,
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                value: _selectedVehicleType,
                decoration: const InputDecoration(labelText: 'Vehicle Type'),
                items: _vehicleTypes.map((type) {
                  return DropdownMenuItem(
                    value: type,
                    child: Text(type),
                  );
                }).toList(),
                onChanged: (val) {
                  if (val != null) {
                    setState(() {
                      _selectedVehicleType = val;
                    });
                  }
                },
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _phoneController,
                decoration: const InputDecoration(
                  labelText: 'Phone Number',
                  prefixIcon: Icon(Icons.phone),
                ),
                keyboardType: TextInputType.phone,
              ),
              const SizedBox(height: 32),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _updateVehicle,
                  child: const Text('Update Vehicle'),
                ),
              ),
              if (_phoneController.text.trim().isNotEmpty) ...[
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      final url = Uri.parse('tel:${_phoneController.text.trim()}');
                      if (await canLaunchUrl(url)) {
                        await launchUrl(url);
                      }
                    },
                    icon: const Icon(Icons.call),
                    label: const Text('Call Owner'),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  void _updateVehicle() async {
    if (_formKey.currentState!.validate()) {
      final updatedVehicle = Vehicle(
        id: widget.vehicle.id,
        vehicleNumber: _numberController.text.trim().toUpperCase(),
        ownerName: _ownerController.text.trim(),
        employeeId: _empIdController.text.trim(),
        vehicleType: _selectedVehicleType,
        phoneNumber: _phoneController.text.trim().isEmpty ? null : _phoneController.text.trim(),
        status: widget.vehicle.status,
        createdDate: widget.vehicle.createdDate,
      );

      final repository = ref.read(vehicleRepositoryProvider);
      await repository.updateVehicle(updatedVehicle);
      await ref.read(vehicleControllerProvider.notifier).loadVehicles();
      
      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Vehicle updated successfully!')),
        );
      }
    }
  }
}

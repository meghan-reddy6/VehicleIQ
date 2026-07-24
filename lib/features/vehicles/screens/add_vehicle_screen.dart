import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../models/vehicle_model.dart';
import '../controllers/vehicle_controller.dart';

class AddVehicleScreen extends ConsumerStatefulWidget {
  final String? initialVehicleNumber;

  const AddVehicleScreen({Key? key, this.initialVehicleNumber}) : super(key: key);

  @override
  ConsumerState<AddVehicleScreen> createState() => _AddVehicleScreenState();
}

class _AddVehicleScreenState extends ConsumerState<AddVehicleScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _numberController;
  final _ownerController = TextEditingController();
  final _empIdController = TextEditingController();
  final _phoneController = TextEditingController();
  String _selectedVehicleType = '4-Wheeler';

  @override
  void initState() {
    super.initState();
    _numberController = TextEditingController(text: widget.initialVehicleNumber ?? '');
  }

  final List<String> _vehicleTypes = ['2-Wheeler', '3-Wheeler', '4-Wheeler', 'Truck', 'Other'];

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
        title: const Text('Add Vehicle'),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.only(left: 16.0, right: 16.0, top: 16.0, bottom: 40.0), // Extra bottom padding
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
                  TextFormField(
                    controller: _phoneController,
                    decoration: const InputDecoration(labelText: 'Phone Number (Optional)'),
                    keyboardType: TextInputType.phone,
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
                  const SizedBox(height: 32),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: _saveVehicle,
                      child: const Text('Save Vehicle'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _saveVehicle() async {
    if (_formKey.currentState!.validate()) {
      final vehicle = Vehicle(
        vehicleNumber: _numberController.text.trim().toUpperCase(),
        ownerName: _ownerController.text.trim(),
        employeeId: _empIdController.text.trim(),
        phoneNumber: _phoneController.text.trim(),
        vehicleType: _selectedVehicleType,
        status: 'Active',
        createdDate: DateFormat('dd-MM-yyyy').format(DateTime.now()),
      );

      final success = await ref.read(vehicleControllerProvider.notifier).addVehicle(vehicle);
      if (success) {
        if (mounted) {
          Navigator.pop(context);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Vehicle saved successfully!')),
          );
        }
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Error saving vehicle. Number might already exist.')),
          );
        }
      }
    }
  }
}

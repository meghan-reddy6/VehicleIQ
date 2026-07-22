class Vehicle {
  final int? id;
  final String vehicleNumber;
  final String? ownerName;
  final String? employeeId;
  final String? vehicleType;
  final String status;
  final String createdDate;

  Vehicle({
    this.id,
    required this.vehicleNumber,
    this.ownerName,
    this.employeeId,
    this.vehicleType,
    required this.status,
    required this.createdDate,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'vehicle_number': vehicleNumber,
      'owner_name': ownerName,
      'employee_id': employeeId,
      'vehicle_type': vehicleType,
      'status': status,
      'created_date': createdDate,
    };
  }

  factory Vehicle.fromMap(Map<String, dynamic> map) {
    return Vehicle(
      id: map['id'],
      vehicleNumber: map['vehicle_number'],
      ownerName: map['owner_name'],
      employeeId: map['employee_id'],
      vehicleType: map['vehicle_type'],
      status: map['status'] ?? 'Active',
      createdDate: map['created_date'],
    );
  }
}

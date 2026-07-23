class ScanLog {
  final int? id;
  final String vehicleNumber;
  final String? ownerName;
  final String? employeeId;
  final String? phoneNumber;
  final String scanDate;
  final String scanResult;

  ScanLog({
    this.id,
    required this.vehicleNumber,
    this.ownerName,
    this.employeeId,
    this.phoneNumber,
    required this.scanDate,
    required this.scanResult,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'vehicle_number': vehicleNumber,
      'owner_name': ownerName,
      'employee_id': employeeId,
      'phone_number': phoneNumber,
      'scan_date': scanDate,
      'scan_result': scanResult,
    };
  }

  factory ScanLog.fromMap(Map<String, dynamic> map) {
    return ScanLog(
      id: map['id'],
      vehicleNumber: map['vehicle_number'],
      ownerName: map['owner_name'],
      employeeId: map['employee_id'],
      phoneNumber: map['phone_number'],
      scanDate: map['scan_date'],
      scanResult: map['scan_result'],
    );
  }
}

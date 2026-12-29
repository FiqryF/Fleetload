enum UserRole {
  admin('admin', 'Admin Logistik'),
  warehouse('warehouse_staff', 'Petugas Gudang'),
  driver('driver', 'Pengemudi');

  const UserRole(this.value, this.label);
  final String value;
  final String label;
}

class Profile {
  const Profile({
    required this.id,
    required this.fullName,
    required this.email,
    required this.role,
    required this.isActive,
    this.phone,
  });

  factory Profile.fromJson(Map<String, dynamic> json) => Profile(
    id: json['id'] as String,
    fullName: json['full_name'] as String,
    email: json['email'] as String,
    role: UserRole.values.firstWhere((role) => role.value == json['role']),
    isActive: json['is_active'] as bool,
    phone: json['phone'] as String?,
  );

  final String id;
  final String fullName;
  final String email;
  final UserRole role;
  final bool isActive;
  final String? phone;
}

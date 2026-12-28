class RoleOption {
  final int roleId;
  final String name;

  RoleOption({required this.roleId, required this.name});

  factory RoleOption.fromJson(Map<String, dynamic> json) {
    return RoleOption(
      roleId: json['roleId'],
      name: (json['name'] ?? '').toString().toUpperCase(),
    );
  }
}

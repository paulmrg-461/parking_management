import 'package:equatable/equatable.dart';

enum UserRole { admin, operator }

class User extends Equatable {
  const User({
    this.id,
    required this.username,
    required this.displayName,
    required this.role,
    this.isActive = true,
    this.isPlatformAdmin = false,
  });

  final int? id;
  final String username;
  final String displayName;
  final UserRole role;
  final bool isActive;

  /// Installation-wide admin (every lot: lot management, diagnostics).
  /// [role] is the lot-level role; the server is the authority for both.
  final bool isPlatformAdmin;

  @override
  List<Object?> get props => [
    id,
    username,
    displayName,
    role,
    isActive,
    isPlatformAdmin,
  ];
}

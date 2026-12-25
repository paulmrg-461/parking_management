import 'dart:convert';

import 'package:cross_file/cross_file.dart';

import '../domain/entities/new_vehicle_info.dart';

/// Identity of a check-in: the fields `check_in` hashes (migration 0176),
/// normalized the same way, plus what the server would NOT notice changing
/// under the same key: the lot, the category and the evidence. Photos are
/// stored under the key, so a new photo sent with an old one would be dropped.
String checkInAttemptOf({
  required int? lotId,
  required String plate,
  required List<XFile> photos,
  NewVehicleInfo? newVehicle,
  bool leftKeys = false,
  int? spotId,
  XFile? video,
}) => jsonEncode([
  lotId,
  normalizePlateText(plate),
  newVehicle?.categoryId,
  _text(newVehicle?.color),
  _text(newVehicle?.brand),
  leftKeys,
  spotId,
  [for (final photo in photos) _fileId(photo)],
  if (video != null) _fileId(video),
]);

/// As `check_in` stores it.
String normalizePlateText(String plate) =>
    plate.replaceAll(RegExp(r'\s'), '').toUpperCase();

/// The form keeps the same file object between retries; in-memory files have
/// no path.
String _fileId(XFile file) =>
    file.path.isEmpty ? '#${identityHashCode(file)}' : file.path;

String? _text(String? value) {
  final trimmed = value?.trim() ?? '';
  return trimmed.isEmpty ? null : trimmed;
}

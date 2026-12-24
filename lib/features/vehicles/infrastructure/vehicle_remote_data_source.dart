import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/error/failure.dart';
import '../../../core/network/supabase_error_mapper.dart';
import '../../../core/network/versioned_write.dart';
import '../../../core/pagination/paged_result.dart';
import '../domain/entities/vehicle.dart';
import 'models/vehicle_dto.dart';

/// PostgREST `or` filter for the registry search: plate, owner name or phone.
/// Only used against a database without the `search_vehicles` RPC.
/// Values are quoted so spaces or commas in a name do not break the expression.
String? vehicleSearchFilter(String raw) {
  final term = raw.trim();
  if (term.isEmpty) {
    return null;
  }
  final value = '"%${term.replaceAll('"', '')}%"';
  return 'plate.ilike.$value,owner_name.ilike.$value,owner_phone.ilike.$value';
}

abstract class VehicleRemoteDataSource {
  Future<List<Vehicle>> list({String? plate});

  Future<PagedResult<Vehicle>> listPage({
    required int limit,
    required int offset,
    String? query,
  });

  Future<Vehicle> create(Map<String, dynamic> payload);

  Future<Vehicle> update(
    int id,
    Map<String, dynamic> payload, {
    int? baseVersion,
    int? lotId,
  });

  Future<void> delete(int id, {int? baseVersion, int? lotId});
}

class SupabaseVehicleRemoteDataSource implements VehicleRemoteDataSource {
  SupabaseVehicleRemoteDataSource(this._client);

  final SupabaseClient _client;

  static const _table = 'vehicles';

  @override
  Future<List<Vehicle>> list({String? plate}) async {
    if (plate != null) {
      try {
        final rows = await _client
            .from(_table)
            .select()
            .eq('plate', plate)
            .order('id');
        return _parse(rows);
      } catch (error) {
        throw mapSupabaseError(error);
      }
    }
    const pageSize = 500;
    final vehicles = <Vehicle>[];
    while (true) {
      final page = await listPage(limit: pageSize, offset: vehicles.length);
      vehicles.addAll(page.items);
      if (page.items.isEmpty || !page.hasMoreAfter(vehicles.length)) {
        return vehicles;
      }
    }
  }

  @override
  Future<PagedResult<Vehicle>> listPage({
    required int limit,
    required int offset,
    String? query,
  }) async {
    final term = query?.trim() ?? '';
    try {
      final result = await _client.rpc(
        'search_vehicles',
        params: {'p_query': term, 'p_limit': limit, 'p_offset': offset},
      );
      return _parsePage(Map<String, dynamic>.from(result as Map));
    } on PostgrestException catch (error) {
      if (error.code != _functionMissing) {
        throw mapSupabaseError(error);
      }
      return _listTablePage((limit: limit, offset: offset), term);
    } catch (error) {
      throw mapSupabaseError(error);
    }
  }

  /// PostgREST does not know the function: the database is older than `0185`.
  static const _functionMissing = 'PGRST202';

  /// The search as it was before `search_vehicles`: same rows, but the server
  /// checks every vehicle, so it is slow on a large registry.
  Future<PagedResult<Vehicle>> _listTablePage(
    ({int limit, int offset}) page,
    String term,
  ) async {
    try {
      var request = _client.from(_table).select();
      final filter = vehicleSearchFilter(term);
      if (filter != null) {
        request = request.or(filter);
      }
      final response = await request
          .order('id')
          .range(page.offset, page.offset + page.limit - 1)
          .count(CountOption.exact);
      return PagedResult(_parse(response.data), total: response.count);
    } catch (error) {
      throw mapSupabaseError(error);
    }
  }

  PagedResult<Vehicle> _parsePage(Map<String, dynamic> body) => PagedResult(
    _parse(List<Map<String, dynamic>>.from(body['items'] as List)),
    total: (body['total'] as num).toInt(),
  );

  List<Vehicle> _parse(List<Map<String, dynamic>> rows) => [
    for (final row in rows) VehicleDto.fromJson(row).toDomain(),
  ];

  @override
  Future<Vehicle> create(Map<String, dynamic> payload) async {
    try {
      final row = await _client.from(_table).insert(payload).select().single();
      return VehicleDto.fromJson(row).toDomain();
    } catch (error) {
      final failure = mapSupabaseError(error);
      throw failure.code == 'DuplicatePlateError'
          ? await _explainDuplicate(failure, payload['plate'] as String)
          : failure;
    }
  }

  /// Plates are global: the duplicate may be a vehicle this lot cannot read.
  /// "Already exists" would send the admin to look for it in a list that does
  /// not show it, so say how the plate gets there instead.
  Future<Failure> _explainDuplicate(Failure duplicate, String plate) async {
    try {
      final readable = await list(plate: plate);
      return readable.isEmpty
          ? ValidationFailure(
              duplicate.message,
              ClientFailureCodes.vehicleNotInLot,
            )
          : duplicate;
    } on Failure {
      return duplicate;
    }
  }

  @override
  Future<Vehicle> update(
    int id,
    Map<String, dynamic> payload, {
    int? baseVersion,
    int? lotId,
  }) async {
    try {
      // Vehicles are global rows: the RPC checks the lot served this vehicle,
      // the admin role and the optimistic version, then returns the new row.
      var request = _client.rpc(
        'update_vehicle_details',
        params: {'p_id': id, 'p_patch': payload, 'p_base_version': baseVersion},
      );
      if (lotId != null) {
        request = request.setHeader('x-lot-id', '$lotId');
      }
      final row = await request;
      return VehicleDto.fromJson(Map<String, dynamic>.from(row as Map))
          .toDomain();
    } catch (error) {
      final failure = mapSupabaseError(error);
      throw failure is VersionConflictFailure
          ? await _conflictWithRow(id, lotId)
          : failure;
    }
  }

  /// The RPC only says that the version is stale. Without the row the conflict
  /// would read as a deletion, whose only way out is to drop the edit.
  Future<Failure> _conflictWithRow(int id, int? lotId) async {
    try {
      return VersionConflictFailure(
        await readRow(_client, _table, match: {'id': id}, lotHeader: lotId),
      );
    } catch (error) {
      return mapSupabaseError(error);
    }
  }

  @override
  Future<void> delete(int id, {int? baseVersion, int? lotId}) async {
    try {
      await deleteVersioned(
        _client,
        _table,
        match: {'id': id},
        baseVersion: baseVersion,
        lotHeader: lotId,
      );
    } catch (error) {
      throw mapSupabaseError(error);
    }
  }
}

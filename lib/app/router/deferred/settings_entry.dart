import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../features/settings/application/booking_protection_cubit.dart';
import '../../../features/settings/application/settings_cubit.dart';
import '../../../features/settings/presentation/settings_page.dart';
import '../../../features/spots/application/load_spot_map_summary.dart';
import '../../../features/spots/domain/repositories/spot_repository.dart';
import '../../di/injection.dart';

/// Deferred entry point (loaded on demand; admin-only).
Widget buildSettingsEntry() => MultiBlocProvider(
  providers: [
    BlocProvider<SettingsCubit>(create: (_) => serviceLocator<SettingsCubit>()),
    if (serviceLocator.isRegistered<BookingProtectionCubit>())
      BlocProvider<BookingProtectionCubit>(
        create: (_) => serviceLocator<BookingProtectionCubit>(),
      ),
  ],
  child: SettingsPage(
    spotMap: serviceLocator.isRegistered<SpotRepository>()
        ? LoadSpotMapSummary(serviceLocator<SpotRepository>())
        : null,
  ),
);

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../features/bay_sensors/application/bay_sensors_cubit.dart';
import '../../../features/bay_sensors/application/bay_settings_cubit.dart';
import '../../../features/spots/application/spots_cubit.dart';
import '../../../features/spots/presentation/spots_page.dart';
import '../../di/injection.dart';

/// Deferred entry point (loaded on demand; admin-only).
Widget buildSpotsEntry({required bool isAdmin}) => MultiBlocProvider(
  providers: [
    BlocProvider<SpotsCubit>(create: (_) => serviceLocator<SpotsCubit>()),
    BlocProvider<BaySensorsCubit>(
      create: (_) => serviceLocator<BaySensorsCubit>(),
    ),
    BlocProvider<BaySettingsCubit>(
      create: (_) => serviceLocator<BaySettingsCubit>(),
    ),
  ],
  child: SpotsPage(isAdmin: isAdmin),
);

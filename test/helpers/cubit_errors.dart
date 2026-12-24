import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

class _Recorder extends BlocObserver {
  final errors = <Object>[];

  @override
  void onError(BlocBase<dynamic> bloc, Object error, StackTrace stackTrace) {
    super.onError(bloc, error, stackTrace);
    errors.add(error);
  }
}

/// Records what cubits hand to `addError` until the test ends. Call it before
/// creating them: each cubit keeps the observer it was created with.
List<Object> recordCubitErrors() {
  final previous = Bloc.observer;
  final recorder = _Recorder();
  Bloc.observer = recorder;
  addTearDown(() => Bloc.observer = previous);
  return recorder.errors;
}

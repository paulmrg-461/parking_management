// Flows against a live Supabase stack: they skip without its dart-defines (see
// `test/integration/`). The operator workflows that need no stack, and always
// run, are in `parking_workflow_test.dart`.
import 'package:flutter_test/flutter_test.dart';

import '../test/integration/supabase_flow_test.dart' as flow;
import '../test/integration/device_gateway_test.dart' as devices;

void main() {
  // Re-export the flow's group so `flutter test -d linux` finds real tests
  // here without duplicating the suite.
  group('supabase flow', flow.main);
  // The device path needs no hardware: it registers a device and speaks the
  // same HTTP protocol the firmware uses.
  group('device gateway', devices.main);
}

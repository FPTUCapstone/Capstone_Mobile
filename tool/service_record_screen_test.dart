import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../integration_test/service_record_device_test.dart'
    show registerVehicleScreenTest;

// Run the device scenario with a real clock and the local API in flutter_tester.
class _LocalBinding extends LiveTestWidgetsFlutterBinding {
  @override
  bool get overrideHttpClient => false;
}

void main() {
  _LocalBinding();
  registerVehicleScreenTest(
    int.parse(Platform.environment['UAT_RECORD_ID']!),
    Platform.environment['NEXT_UAT_PASSWORD']!,
  );
}

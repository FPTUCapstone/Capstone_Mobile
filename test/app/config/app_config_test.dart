import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/app/config/app_config.dart';
import 'package:trip_mate_mobile/app/config/environment.dart';

void main() {
  test('multiDayTripsEnabled defaults to false', () {
    final config = AppConfig(
      environment: Environment.development,
      apiBaseUrl: Uri.parse('https://api.test.invalid'),
    );

    expect(config.multiDayTripsEnabled, isFalse);
  });

  test('multiDayTripsEnabled can be enabled explicitly', () {
    final config = AppConfig(
      environment: Environment.production,
      apiBaseUrl: Uri.parse('https://api.test.invalid'),
      multiDayTripsEnabled: true,
    );

    expect(config.multiDayTripsEnabled, isTrue);
  });

  test('AppConfig.fromEnvironment defaults multiDayTripsEnabled to false', () {
    final config = AppConfig.fromEnvironment();

    expect(config.multiDayTripsEnabled, isFalse);
  });
}

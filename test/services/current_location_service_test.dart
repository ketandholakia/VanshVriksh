// The Dart half of the current-location channel: reply parsing and the
// mapping of platform error codes to actionable text.
//
// The native half lives in android/app/src/main/kotlin/.../MainActivity.kt;
// these tests pin the contract both sides share.

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:vanshvriksh/services/current_location_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel(
    'io.github.ketandholakia.vanshvriksh/current_location',
  );
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  void answerWith(Future<Object?> Function(MethodCall call) handler) {
    messenger.setMockMethodCallHandler(channel, handler);
  }

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('returns the fix reported by the platform', () async {
    answerWith((call) async {
      expect(call.method, 'currentLocation');
      return <String, double>{'latitude': 52.52, 'longitude': 13.405};
    });

    final location = await const CurrentLocationService().resolve();

    expect(location.latitude, 52.52);
    expect(location.longitude, 13.405);
  });

  test('maps a denied permission to advice about the denied request', () async {
    answerWith((call) async {
      throw PlatformException(code: 'denied', message: 'nope');
    });

    await expectLater(
      const CurrentLocationService().resolve(),
      throwsA(
        isA<CurrentLocationException>()
            .having(
              (e) => e.code,
              'code',
              CurrentLocationException.permissionDenied,
            )
            .having((e) => e.userMessage, 'userMessage', contains('denied')),
      ),
    );
  });

  test('maps a permanent denial to the system-settings hint', () async {
    answerWith((call) async {
      throw PlatformException(code: 'deniedForever', message: 'blocked');
    });

    await expectLater(
      const CurrentLocationService().resolve(),
      throwsA(
        isA<CurrentLocationException>().having(
          (e) => e.userMessage,
          'userMessage',
          contains('system settings'),
        ),
      ),
    );
  });

  test('treats a missing channel as unavailable instead of crashing', () async {
    answerWith((call) async {
      throw MissingPluginException('no native side');
    });

    await expectLater(
      const CurrentLocationService().resolve(),
      throwsA(
        isA<CurrentLocationException>().having(
          (e) => e.code,
          'code',
          CurrentLocationException.unavailable,
        ),
      ),
    );
  });

  test('rejects a reply without coordinates', () async {
    answerWith((call) async => <String, double>{});

    await expectLater(
      const CurrentLocationService().resolve(),
      throwsA(isA<CurrentLocationException>()),
    );
  });
}

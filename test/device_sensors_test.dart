import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_walk/platform/device_sensors.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = EventChannel('open_walk/steps');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  tearDown(() => messenger.setMockStreamHandler(channel, null));

  test('counts only new steps and stops at once', () async {
    late MockStreamHandlerEventSink sink;
    messenger.setMockStreamHandler(
        channel,
        MockStreamHandler.inline(onListen: (_, events) {
          sink = events;
        }));
    final counts = <int>[];
    final subscription =
        DeviceSensors().steps().listen((e) => counts.add(e.count));
    await pumpEventQueue();
    for (final total in [5000, 5003, 5003, 5010]) {
      sink.success([total, 1000]);
    }
    await pumpEventQueue();
    expect(counts, [3, 7]);
    // Must not wait for the next step.
    await subscription.cancel().timeout(const Duration(seconds: 1));
  });
}

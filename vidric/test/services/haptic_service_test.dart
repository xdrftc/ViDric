import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vidric/services/haptic_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('HapticService Unit Tests', () {
    late HapticService service;
    final List<MethodCall> methodCalls = <MethodCall>[];

    setUp(() {
      service = HapticService.instance;
      methodCalls.clear();

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        const MethodChannel('com.example.vidric/haptic'),
        (MethodCall call) async {
          methodCalls.add(call);
          return true;
        },
      );
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        const MethodChannel('com.example.vidric/haptic'),
        null,
      );
    });

    test('trigger dispatches triggerHaptic method call with arguments', () async {
      await service.trigger(
        lowMotor: 120,
        highMotor: 220,
        durationMs: 150,
        effectType: 1,
      );

      expect(methodCalls.length, equals(1));
      expect(methodCalls.first.method, equals('triggerHaptic'));
      final args = methodCalls.first.arguments as Map<dynamic, dynamic>;
      expect(args['lowMotor'], equals(120));
      expect(args['highMotor'], equals(220));
      expect(args['durationMs'], equals(150));
      expect(args['effectType'], equals(1));

      expect(service.lastEvent.value, isNotNull);
      expect(service.lastEvent.value!.lowMotor, equals(120));
      expect(service.lastEvent.value!.highMotor, equals(220));
      expect(service.lastEvent.value!.effectType, equals(1));
      expect(service.lastEvent.value!.isStop, isFalse);
    });

    test('stop dispatches stopHaptic and records stop event', () async {
      await service.stop();

      expect(methodCalls.length, equals(1));
      expect(methodCalls.first.method, equals('stopHaptic'));
      expect(service.lastEvent.value, isNotNull);
      expect(service.lastEvent.value!.isStop, isTrue);
    });
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vidric/models/custom_button_model.dart';
import 'package:vidric/services/custom_button_service.dart';
import 'package:vidric/widgets/add_edit_button_dialog.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    CustomButtonService.resetInstance();
    await CustomButtonService.instance.init();
  });

  group('AddEditButtonDialog Widget Tests', () {
    testWidgets('renders button size section and customizes width and height', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      CustomButtonModel? savedButton;

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) {
              return ElevatedButton(
                onPressed: () async {
                  savedButton = await showDialog<CustomButtonModel>(
                    context: context,
                    builder: (context) => const AddEditButtonDialog(),
                  );
                },
                child: const Text('OPEN DIALOG'),
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Open dialog
      await tester.tap(find.text('OPEN DIALOG'));
      await tester.pumpAndSettle();

      // Verify header exists
      expect(find.text('TAMBAH TOMBOL BARU'), findsOneWidget);

      // Scroll to size section
      await tester.scrollUntilVisible(
        find.text('UKURAN TOMBOL (SIZE):'),
        100,
        scrollable: find.byType(Scrollable).first,
      );

      expect(find.text('UKURAN TOMBOL (SIZE):'), findsOneWidget);
      expect(find.text('54 x 54 px'), findsOneWidget);

      // Verify preset chips exist
      expect(find.text('KECIL'), findsOneWidget);
      expect(find.text('SEDANG'), findsOneWidget);
      expect(find.text('BESAR'), findsOneWidget);
      expect(find.text('EKSTRA'), findsOneWidget);

      // Select BESAR (66px)
      await tester.tap(find.text('BESAR'));
      await tester.pumpAndSettle();

      expect(find.text('66 x 66 px'), findsOneWidget);

      // Save button
      await tester.tap(find.text('TAMBAHKAN KE KOKPIT'));
      await tester.pumpAndSettle();

      expect(savedButton, isNotNull);
      expect(savedButton!.width, equals(66.0));
      expect(savedButton!.height, equals(66.0));
    });
  });
}

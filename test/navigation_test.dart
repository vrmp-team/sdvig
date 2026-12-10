import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sdvig/diary.dart';
import 'package:sdvig/main.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tz;

void main() {
  setUpAll(() async {
    tz.initializeTimeZones();
    await initializeDateFormatting('ru');
  });

  for (final width in [360.0, 390.0]) {
    testWidgets('main screens at ${width.toInt()} dp and 150% text', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 800);
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      SharedPreferences.setMockInitialValues({});
      final diary = Diary(
        await SharedPreferences.getInstance(),
        deviceZone: 'Asia/Novosibirsk',
      );
      await tester.pumpWidget(SdvigApp(diary: diary));
      await tester.tap(find.text('Открыть демодневник'));
      await tester.pumpAndSettle();
      expect(find.text('События на сегодня'), findsOneWidget);
      expect(tester.takeException(), isNull);

      for (final label in ['Задачи', 'Заметки', 'Статистика', 'Расписание']) {
        await tester.tap(find.bySemanticsLabel(label).last);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }

      await tester.tap(find.text('Добавить запись'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Событие').last);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextFormField).first,
        'Встреча для проверки',
      );
      await tester.tap(find.text('Сохранить событие'));
      await tester.pumpAndSettle();
      expect(
        diary.events.any((event) => event.title == 'Встреча для проверки'),
        isTrue,
      );
      expect(tester.takeException(), isNull);
    });
  }
}

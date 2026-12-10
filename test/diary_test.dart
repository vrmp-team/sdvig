import 'package:flutter_test/flutter_test.dart';
import 'package:sdvig/diary.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tz;

void main() {
  setUpAll(tz.initializeTimeZones);

  late SharedPreferences preferences;
  late Diary diary;
  final now = DateTime.utc(2026, 11, 16, 5);

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    preferences = await SharedPreferences.getInstance();
    diary = Diary(
      preferences,
      clock: () => now,
      deviceZone: 'Asia/Novosibirsk',
    );
    final code = diary.requestCode('student@example.org');
    diary.verifyCode(code);
  });

  test(
    'a biweekly series is inclusive and changing one label is independent',
    () {
      final day = DateTime.utc(2026, 11, 16);
      final start = diary.at(day, 9, 0);
      final firstId = diary.saveEvent(
        title: 'Математика',
        location: '304',
        start: start,
        end: start.add(const Duration(minutes: 90)),
        stepWeeks: 2,
        until: DateTime.utc(2026, 12, 14),
      );
      expect(diary.events.map((event) => dateKey(diary.local(event.start))), [
        '2026-11-16',
        '2026-11-30',
        '2026-12-14',
      ]);

      diary.saveLabel(
        name: 'Посетил',
        color: LabelColor.green,
        archived: false,
      );
      final label = diary.labels.single;
      diary.setLabel(diary.event(firstId)!, label.id);
      diary.saveLabel(
        existing: label,
        name: label.name,
        color: label.color,
        archived: true,
      );
      expect(diary.activeLabels, isEmpty);
      expect(diary.report(day, DateTime.utc(2026, 12, 14)).values.single, 1);
      expect(diary.events.where((event) => event.labelId != null).length, 1);
    },
  );

  test(
    'moving an event retains linked records and deleting it cascades',
    () async {
      final start = diary.at(diary.today, 9, 0);
      final id = diary.saveEvent(
        title: 'Встреча',
        location: '',
        start: start,
        end: start.add(const Duration(hours: 1)),
      );
      diary.saveNote(text: 'К встрече', eventId: id);
      diary.saveNote(text: 'Ко дню', date: diary.today);
      diary.saveDeadline(eventId: id, title: 'Сдать отчёт', due: start);
      diary.saveEvent(
        existing: diary.event(id),
        title: 'Встреча',
        location: '',
        start: start.add(const Duration(days: 1)),
        end: start.add(const Duration(hours: 25)),
      );
      expect(diary.deadlines.single.due, start);
      expect(
        diary.notes.where((note) => note.eventId == id).single.text,
        'К встрече',
      );

      await diary.flush();
      final restored = Diary(preferences, clock: () => now);
      expect(restored.email, 'student@example.org');
      expect(restored.event(id)?.start, start.add(const Duration(days: 1)));
      restored.removeEvent(id);
      expect(restored.deadlines, isEmpty);
      expect(restored.notes.single.text, 'Ко дню');
    },
  );

  test('ambiguous and skipped local times follow the recurrence rules', () {
    diary.changeZone('America/New_York');
    expect(
      diary.at(DateTime.utc(2026, 3, 8), 2, 30),
      DateTime.utc(2026, 3, 8, 7, 30),
    );
    expect(
      diary.at(DateTime.utc(2026, 11, 1), 1, 30),
      DateTime.utc(2026, 11, 1, 5, 30),
    );
  });
}

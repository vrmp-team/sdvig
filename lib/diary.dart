import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;

DateTime dayOf(DateTime date) => DateTime.utc(date.year, date.month, date.day);
DateTime moveDay(DateTime date, int days) =>
    DateTime.utc(date.year, date.month, date.day + days);
DateTime monday(DateTime date) => moveDay(date, 1 - date.weekday);
String dateKey(DateTime date) => dayOf(date).toIso8601String().substring(0, 10);

enum LabelColor { green, amber, red, blue, gray }

class DiaryLabel {
  const DiaryLabel(this.id, this.name, this.color, {this.archived = false});

  final String id;
  final String name;
  final LabelColor color;
  final bool archived;

  factory DiaryLabel.fromJson(Map<String, dynamic> json) => DiaryLabel(
    json['id'] as String,
    json['name'] as String,
    LabelColor.values.byName(json['color'] as String),
    archived: json['archived'] as bool,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'color': color.name,
    'archived': archived,
  };
}

class DiaryEvent {
  const DiaryEvent({
    required this.id,
    required this.title,
    required this.start,
    required this.end,
    this.location = '',
    this.labelId,
    this.seriesId,
  });

  final String id;
  final String title;
  final DateTime start;
  final DateTime end;
  final String location;
  final String? labelId;
  final String? seriesId;

  factory DiaryEvent.fromJson(Map<String, dynamic> json) => DiaryEvent(
    id: json['id'] as String,
    title: json['title'] as String,
    start: DateTime.parse(json['start'] as String),
    end: DateTime.parse(json['end'] as String),
    location: json['location'] as String,
    labelId: json['labelId'] as String?,
    seriesId: json['seriesId'] as String?,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'start': start.toUtc().toIso8601String(),
    'end': end.toUtc().toIso8601String(),
    'location': location,
    'labelId': labelId,
    'seriesId': seriesId,
  };
}

class DiaryNote {
  const DiaryNote(this.id, this.text, {this.eventId, this.date})
    : assert((eventId == null) != (date == null));

  final String id;
  final String text;
  final String? eventId;
  final DateTime? date;

  factory DiaryNote.fromJson(Map<String, dynamic> json) => DiaryNote(
    json['id'] as String,
    json['text'] as String,
    eventId: json['eventId'] as String?,
    date: DateTime.tryParse(json['date'] as String? ?? ''),
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'text': text,
    'eventId': eventId,
    'date': date?.toIso8601String(),
  };
}

enum ReminderMode { inherited, off, custom }

class Deadline {
  const Deadline(
    this.id,
    this.eventId,
    this.title,
    this.due, {
    this.completedAt,
    this.mode = ReminderMode.inherited,
    this.leadMinutes,
  });

  final String id;
  final String eventId;
  final String title;
  final DateTime due;
  final DateTime? completedAt;
  final ReminderMode mode;
  final int? leadMinutes;

  bool get done => completedAt != null;

  factory Deadline.fromJson(Map<String, dynamic> json) => Deadline(
    json['id'] as String,
    json['eventId'] as String,
    json['title'] as String,
    DateTime.parse(json['due'] as String),
    completedAt: DateTime.tryParse(json['completedAt'] as String? ?? ''),
    mode: ReminderMode.values.byName(json['mode'] as String),
    leadMinutes: json['leadMinutes'] as int?,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'eventId': eventId,
    'title': title,
    'due': due.toUtc().toIso8601String(),
    'completedAt': completedAt?.toUtc().toIso8601String(),
    'mode': mode.name,
    'leadMinutes': leadMinutes,
  };
}

class _Account {
  _Account({required this.zone});

  final events = <DiaryEvent>[];
  final labels = <DiaryLabel>[];
  final notes = <DiaryNote>[];
  final deadlines = <Deadline>[];
  String zone;
  bool reminders = false;
  int reminderMinutes = 60;
  DateTime? plusUntil;

  factory _Account.fromJson(Map<String, dynamic> json) {
    final account = _Account(zone: json['zone'] as String)
      ..reminders = json['reminders'] as bool
      ..reminderMinutes = json['reminderMinutes'] as int
      ..plusUntil = DateTime.tryParse(json['plusUntil'] as String? ?? '');
    account.events.addAll(
      (json['events'] as List).cast<Map<String, dynamic>>().map(
        DiaryEvent.fromJson,
      ),
    );
    account.labels.addAll(
      (json['labels'] as List).cast<Map<String, dynamic>>().map(
        DiaryLabel.fromJson,
      ),
    );
    account.notes.addAll(
      (json['notes'] as List).cast<Map<String, dynamic>>().map(
        DiaryNote.fromJson,
      ),
    );
    account.deadlines.addAll(
      (json['deadlines'] as List).cast<Map<String, dynamic>>().map(
        Deadline.fromJson,
      ),
    );
    return account;
  }

  Map<String, Object?> toJson() => {
    'zone': zone,
    'reminders': reminders,
    'reminderMinutes': reminderMinutes,
    'plusUntil': plusUntil?.toUtc().toIso8601String(),
    'events': events,
    'labels': labels,
    'notes': notes,
    'deadlines': deadlines,
  };
}

class DiaryError implements Exception {
  const DiaryError(this.message);

  final String message;
}

class Diary extends ChangeNotifier {
  Diary(this._preferences, {DateTime Function()? clock, String? deviceZone})
    : _clock = clock ?? DateTime.now,
      _deviceZone = deviceZone ?? DateTime.now().timeZoneName {
    final saved = _preferences.getString(_storageKey);
    if (saved == null) return;
    final json = jsonDecode(saved) as Map<String, dynamic>;
    (json['accounts'] as Map<String, dynamic>).forEach((email, data) {
      _accounts[email] = _Account.fromJson(data as Map<String, dynamic>);
    });
    final active = json['email'] as String?;
    final expires = DateTime.tryParse(json['sessionUntil'] as String? ?? '');
    if (_accounts.containsKey(active) &&
        expires != null &&
        expires.isAfter(now)) {
      email = active;
      _sessionUntil = expires;
    }
  }

  static const _storageKey = 'sdvig.diary.v1';
  static const demoEmail = 'demo@sdvig.local';
  final SharedPreferences _preferences;
  final DateTime Function() _clock;
  final String _deviceZone;
  final _accounts = <String, _Account>{};
  final _random = Random.secure();
  Future<void> _writes = Future.value();
  String? email;
  DateTime? _sessionUntil;
  String? _pendingEmail;
  String? _pendingCode;
  DateTime? _codeUntil;
  int _attempts = 0;
  bool storageError = false;

  DateTime get now => _clock().toUtc();
  _Account get _account => _accounts[email]!;
  String get zone => _account.zone;
  List<String> get zones => tz.timeZoneDatabase.locations.keys.toList()..sort();
  tz.Location get _zone => tz.getLocation(zone);
  DateTime local(DateTime date) => tz.TZDateTime.from(date, _zone);
  DateTime get today => dayOf(local(now));
  DateTime at(DateTime date, int hour, int minute) {
    final time = tz.TZDateTime(
      _zone,
      date.year,
      date.month,
      date.day,
      hour,
      minute,
    );
    final naive = DateTime.utc(date.year, date.month, date.day, hour, minute);
    final expected = DateTime.utc(
      time.year,
      time.month,
      time.day,
      time.hour,
      time.minute,
    );
    final firstMinute = time.toUtc().subtract(const Duration(hours: 26));
    final priorOffset = local(firstMinute).timeZoneOffset;
    final priorCandidate = naive.subtract(priorOffset);
    if (!priorCandidate.isAfter(time) &&
        local(priorCandidate).timeZoneOffset == priorOffset) {
      return priorCandidate;
    }
    // A spring-forward gap retains the requested minutes with the old offset.
    return (expected == naive ? time : local(priorCandidate)).toUtc();
  }

  bool get plus => plusUntil?.isAfter(now) ?? false;
  DateTime? get plusUntil => _account.plusUntil;
  bool get reminders => _account.reminders;
  int get reminderMinutes => plus ? _account.reminderMinutes : 60;

  List<DiaryEvent> get events =>
      [..._account.events]
        ..sort((a, b) => _compare(a.start, b.start, a.id, b.id));
  List<DiaryLabel> get labels =>
      [..._account.labels]
        ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  List<DiaryLabel> get activeLabels =>
      labels.where((label) => !label.archived).toList();
  List<DiaryNote> get notes => _account.notes.reversed.toList();
  List<Deadline> get deadlines =>
      [..._account.deadlines]
        ..sort((a, b) => _compare(a.due, b.due, a.id, b.id));

  int _compare(DateTime a, DateTime b, String aId, String bId) =>
      a == b ? aId.compareTo(bId) : a.compareTo(b);

  DiaryEvent? event(String? id) =>
      _account.events.where((e) => e.id == id).firstOrNull;
  DiaryLabel? label(String? id) =>
      _account.labels.where((e) => e.id == id).firstOrNull;
  DiaryNote? note(String id) =>
      _account.notes.where((e) => e.id == id).firstOrNull;
  Deadline? deadline(String id) =>
      _account.deadlines.where((e) => e.id == id).firstOrNull;

  bool isOverdue(Deadline item) => !item.done && item.due.isBefore(now);

  List<DiaryEvent> eventsBetween(DateTime from, DateTime to) =>
      events.where((item) {
        final date = dayOf(local(item.start));
        return !date.isBefore(from) && !date.isAfter(to);
      }).toList();

  Map<DiaryLabel, int> report(DateTime from, DateTime to, {String? labelId}) {
    final counts = <String, int>{};
    for (final item in eventsBetween(from, to)) {
      if (item.labelId case final id?) {
        counts.update(id, (count) => count + 1, ifAbsent: () => 1);
      }
    }
    return {
      for (final item in labels)
        if (labelId == null ? counts.containsKey(item.id) : labelId == item.id)
          item: counts[item.id] ?? 0,
    };
  }

  String exportReport(DateTime from, DateTime to, {String? labelId}) {
    if (!plus) throw const DiaryError('Выгрузка доступна с Плюсом');
    final csv = StringBuffer('period_from,period_to,label_name,count\r\n');
    for (final entry in report(from, to, labelId: labelId).entries) {
      var name = entry.key.name;
      if (RegExp(r'^[=+@\-\t\r\n]').hasMatch(name)) name = "'$name";
      final quoted = '"${name.replaceAll('"', '""')}"';
      csv.write('${dateKey(from)},${dateKey(to)},$quoted,${entry.value}\r\n');
    }
    return csv.toString();
  }

  String requestCode(String address) {
    final normalized = address.trim().toLowerCase();
    if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(normalized)) {
      throw const DiaryError('Введите корректный адрес почты');
    }
    _pendingEmail = normalized;
    _pendingCode = _random.nextInt(1000000).toString().padLeft(6, '0');
    _codeUntil = now.add(const Duration(minutes: 10));
    _attempts = 0;
    return _pendingCode!;
  }

  void verifyCode(String code) {
    if (_pendingEmail == null ||
        _attempts >= 5 ||
        !(_codeUntil?.isAfter(now) ?? false)) {
      throw const DiaryError('Запросите новый код');
    }
    _attempts++;
    if (code != _pendingCode) throw const DiaryError('Неверный код');
    _signIn(_pendingEmail!);
  }

  void openDemo() => _signIn(demoEmail);

  void _signIn(String address) {
    final isNew = !_accounts.containsKey(address);
    _accounts.putIfAbsent(
      address,
      () => _Account(
        zone: tz.timeZoneDatabase.locations.containsKey(_deviceZone)
            ? _deviceZone
            : 'Asia/Novosibirsk',
      ),
    );
    email = address;
    _sessionUntil = now.add(const Duration(days: 14));
    _pendingEmail = _pendingCode = null;
    if (address == demoEmail && isNew) _seedDemo();
    _changed();
  }

  void signOut() {
    email = null;
    _sessionUntil = null;
    _changed();
  }

  void deleteAccount() {
    _accounts.remove(email);
    signOut();
  }

  void changeZone(String value) {
    tz.getLocation(value);
    _account.zone = value;
    _changed();
  }

  void saveReminders(bool enabled, int minutes) {
    _account.reminders = enabled;
    if (plus) _account.reminderMinutes = minutes.clamp(5, 10080);
    _changed();
  }

  void activateDemoPlus({required bool year}) {
    final anchor = plus ? plusUntil!.toUtc() : now;
    final target = DateTime.utc(anchor.year, anchor.month + (year ? 12 : 1));
    final lastDay = DateTime.utc(target.year, target.month + 1, 0).day;
    _account.plusUntil = DateTime.utc(
      target.year,
      target.month,
      min(anchor.day, lastDay),
      anchor.hour,
      anchor.minute,
      anchor.second,
      anchor.millisecond,
      anchor.microsecond,
    );
    _changed();
  }

  void saveLabel({
    DiaryLabel? existing,
    required String name,
    required LabelColor color,
    required bool archived,
  }) {
    name = name.trim();
    if (name.isEmpty || name.charactersLength > 32) {
      throw const DiaryError('Введите от 1 до 32 символов');
    }
    if (labels.any(
      (item) =>
          item.id != existing?.id &&
          item.name.toLowerCase() == name.toLowerCase(),
    )) {
      throw const DiaryError('Метка с таким названием уже есть');
    }
    if (!archived &&
        (existing == null || existing.archived) &&
        !plus &&
        activeLabels.length >= 5) {
      throw const DiaryError('Можно использовать до 5 активных меток');
    }
    _replace(
      _account.labels,
      DiaryLabel(existing?.id ?? _id(), name, color, archived: archived),
      (item) => item.id == existing?.id,
    );
    _changed();
  }

  void setLabel(DiaryEvent item, String? labelId) {
    if (labelId != null && !activeLabels.any((label) => label.id == labelId)) {
      throw const DiaryError('Выберите активную метку');
    }
    saveEvent(
      existing: item,
      title: item.title,
      location: item.location,
      start: item.start,
      end: item.end,
      labelId: labelId,
    );
  }

  String saveEvent({
    DiaryEvent? existing,
    required String title,
    required String location,
    required DateTime start,
    required DateTime end,
    String? labelId,
    int stepWeeks = 0,
    DateTime? until,
  }) {
    title = title.trim();
    location = location.trim();
    if (title.isEmpty ||
        title.charactersLength > 120 ||
        location.charactersLength > 200 ||
        !end.isAfter(start) ||
        end.difference(start) > const Duration(days: 1)) {
      throw const DiaryError('Проверьте название, место и время события');
    }
    _requireActiveLabel(labelId, existing?.labelId);
    final localStart = local(start);
    final first = dayOf(localStart);
    final dates = [first];
    if (stepWeeks != 0) {
      if (existing != null ||
          (stepWeeks != 1 && stepWeeks != 2) ||
          until == null ||
          until.isBefore(first) ||
          until.difference(first).inDays > 365) {
        throw const DiaryError('Серия должна длиться от 1 до 366 дней');
      }
      for (
        var date = moveDay(first, 7 * stepWeeks);
        !date.isAfter(until);
        date = moveDay(date, 7 * stepWeeks)
      ) {
        dates.add(date);
      }
    }
    final seriesId = stepWeeks == 0 ? existing?.seriesId : _id();
    final firstId = existing?.id ?? _id();
    final duration = end.difference(start);
    for (final date in dates) {
      final occurrenceStart = date == first
          ? start
          : at(date, localStart.hour, localStart.minute);
      final item = DiaryEvent(
        id: date == first ? firstId : _id(),
        title: title,
        start: occurrenceStart,
        end: occurrenceStart.add(duration),
        location: location,
        labelId: labelId,
        seriesId: seriesId,
      );
      _replace(_account.events, item, (event) => event.id == item.id);
    }
    _changed();
    return firstId;
  }

  void _requireActiveLabel(String? id, String? currentId) {
    if (id != null &&
        id != currentId &&
        !activeLabels.any((label) => label.id == id)) {
      throw const DiaryError('Выберите активную метку');
    }
  }

  void removeEvent(String id) {
    _account.events.removeWhere((item) => item.id == id);
    _account.notes.removeWhere((item) => item.eventId == id);
    _account.deadlines.removeWhere((item) => item.eventId == id);
    _changed();
  }

  void saveNote({
    DiaryNote? existing,
    required String text,
    String? eventId,
    DateTime? date,
  }) {
    text = text.trim();
    if (text.isEmpty || text.charactersLength > 4000) {
      throw const DiaryError('Введите от 1 до 4 000 символов');
    }
    if (existing == null && !plus && notes.length >= 50) {
      throw const DiaryError('Достигнут лимит в 50 заметок');
    }
    eventId = existing == null ? eventId : existing.eventId;
    date = existing == null ? date : existing.date;
    if ((eventId == null) == (date == null) ||
        (eventId != null && event(eventId) == null)) {
      throw const DiaryError('Выберите день или существующее событие');
    }
    _replace(
      _account.notes,
      DiaryNote(existing?.id ?? _id(), text, eventId: eventId, date: date),
      (item) => item.id == existing?.id,
    );
    _changed();
  }

  void removeNote(String id) {
    _account.notes.removeWhere((item) => item.id == id);
    _changed();
  }

  void saveDeadline({
    Deadline? existing,
    required String eventId,
    required String title,
    required DateTime due,
    ReminderMode? mode,
    int? leadMinutes,
  }) {
    title = title.trim();
    if (title.isEmpty || title.charactersLength > 120) {
      throw const DiaryError('Введите от 1 до 120 символов');
    }
    if (event(eventId) == null) {
      throw const DiaryError('Выберите существующее событие');
    }
    if (existing == null) _checkOpenDeadlineLimit();
    final effectiveMode = plus && mode != null
        ? mode
        : (existing?.mode ?? ReminderMode.inherited);
    final minutes = effectiveMode == ReminderMode.custom
        ? (plus && mode != null ? leadMinutes : existing?.leadMinutes)
        : null;
    if (effectiveMode == ReminderMode.custom &&
        (minutes == null || minutes < 5 || minutes > 10080)) {
      throw const DiaryError('Введите интервал от 5 до 10 080 минут');
    }
    _putDeadline(
      Deadline(
        existing?.id ?? _id(),
        existing?.eventId ?? eventId,
        title,
        due,
        completedAt: existing?.completedAt,
        mode: effectiveMode,
        leadMinutes: minutes,
      ),
    );
  }

  void toggleDeadline(Deadline item) {
    if (item.done) _checkOpenDeadlineLimit();
    _putDeadline(
      Deadline(
        item.id,
        item.eventId,
        item.title,
        item.due,
        completedAt: item.done ? null : now,
        mode: item.mode,
        leadMinutes: item.leadMinutes,
      ),
    );
  }

  void _checkOpenDeadlineLimit() {
    if (!plus && deadlines.where((item) => !item.done).length >= 30) {
      throw const DiaryError('Достигнут лимит в 30 открытых сроков');
    }
  }

  void _putDeadline(Deadline item) {
    _replace(_account.deadlines, item, (old) => old.id == item.id);
    _changed();
  }

  void removeDeadline(String id) {
    _account.deadlines.removeWhere((item) => item.id == id);
    _changed();
  }

  void _replace<T>(List<T> items, T replacement, bool Function(T) match) {
    final index = items.indexWhere(match);
    if (index == -1) {
      items.add(replacement);
    } else {
      items[index] = replacement;
    }
  }

  String _id() => List.generate(
    16,
    (_) => _random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();

  void _changed() {
    final snapshot = jsonEncode({
      'email': email,
      'accounts': _accounts,
      'sessionUntil': _sessionUntil?.toIso8601String(),
    });
    _writes = _writes.then((_) async {
      try {
        final saved = await _preferences.setString(_storageKey, snapshot);
        if (!saved) throw const DiaryError('Ошибка локального хранилища');
        if (storageError) {
          storageError = false;
          notifyListeners();
        }
      } catch (_) {
        storageError = true;
        notifyListeners();
      }
    });
    notifyListeners();
  }

  Future<void> flush() => _writes;

  void _seedDemo() {
    final attended = DiaryLabel(_id(), 'Посетил', LabelColor.green);
    final work = DiaryLabel(_id(), 'Работа', LabelColor.blue);
    final pending = DiaryLabel(_id(), 'Под вопросом', LabelColor.amber);
    _account.labels.addAll([attended, work, pending]);
    final date = today;
    DiaryEvent add(
      String title,
      DateTime date,
      int hour,
      int minute,
      String place, [
      DiaryLabel? label,
    ]) {
      final start = at(date, hour, minute);
      final item = DiaryEvent(
        id: _id(),
        title: title,
        start: start,
        end: start.add(const Duration(minutes: 60)),
        location: place,
        labelId: label?.id,
      );
      _account.events.add(item);
      return item;
    }

    final classEvent = add('Математика', date, 9, 0, 'Аудитория 304', attended);
    final project = add('Встреча по проекту', date, 11, 30, 'Коворкинг', work);
    add('Английский язык', date, 14, 0, 'Аудитория 212', pending);
    add('Обсуждение диплома', moveDay(date, 1), 12, 0, 'Онлайн');
    add('Консультация', moveDay(date, 2), 10, 0, 'Аудитория 418');
    final first = monday(date);
    if (date != first) {
      add('Лекция по математике', first, 9, 0, 'Аудитория 304', attended);
    }
    _account.notes.addAll([
      DiaryNote(
        _id(),
        'Уточнить требования к практической работе. Взять конспект с прошлой пары.',
        eventId: classEvent.id,
      ),
      DiaryNote(
        _id(),
        'На встрече обсудить первый экран и список задач на следующую неделю.',
        eventId: project.id,
      ),
      DiaryNote(
        _id(),
        'Проверить расписание на следующую неделю и сохранить материалы к занятиям.',
        date: date,
      ),
    ]);
    _account.deadlines.addAll([
      Deadline(
        _id(),
        project.id,
        'Уточнить план проекта',
        at(moveDay(date, -1), 18, 0),
      ),
      Deadline(
        _id(),
        classEvent.id,
        'Сдать практическую работу',
        at(moveDay(date, 1), 18, 0),
      ),
      Deadline(
        _id(),
        project.id,
        'Отправить макеты',
        at(moveDay(date, 3), 16, 0),
      ),
      Deadline(
        _id(),
        project.id,
        'Подготовить вопросы к встрече',
        at(moveDay(date, -1), 12, 0),
        completedAt: now.subtract(const Duration(days: 1)),
      ),
    ]);
  }
}

extension on String {
  int get charactersLength => runes.length;
}

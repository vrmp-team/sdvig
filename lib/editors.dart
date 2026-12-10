part of 'main.dart';

final _firstDate = DateTime(1900);
final _lastDate = DateTime(2200, 12, 31);

Future<DateTime?> _pickDate(
  BuildContext context,
  Diary diary,
  DateTime initial,
) async {
  final date = await showDatePicker(
    context: context,
    initialDate: initial,
    firstDate: _firstDate,
    lastDate: _lastDate,
    currentDate: diary.today,
  );
  return date == null ? null : dayOf(date);
}

String? _requiredText(String? value, int max, String emptyMessage) {
  final length = (value ?? '').trim().runes.length;
  if (length == 0) return emptyMessage;
  if (length > max) return 'Максимум $max символов';
  return null;
}

class _FieldRow extends StatelessWidget {
  const _FieldRow(this.icon, this.title, this.value, this.onTap);

  final IconData icon;
  final String title;
  final String value;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    minTileHeight: 52,
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
    leading: Icon(icon, size: 21, color: _muted),
    title: Text(title),
    subtitle: Text(value, style: const TextStyle(color: _muted)),
    trailing: onTap == null
        ? null
        : const Icon(Icons.chevron_right, size: 19, color: _muted),
    onTap: onTap,
  );
}

class _DateTimeFields extends StatelessWidget {
  const _DateTimeFields(
    this.diary, {
    required this.date,
    required this.time,
    required this.dateLabel,
    required this.timeLabel,
    required this.onDate,
    required this.onTime,
  });

  final Diary diary;
  final DateTime date;
  final TimeOfDay time;
  final String dateLabel;
  final String timeLabel;
  final ValueChanged<DateTime> onDate;
  final ValueChanged<TimeOfDay> onTime;

  @override
  Widget build(BuildContext context) => _Panel(
    padding: EdgeInsets.zero,
    child: Column(
      children: [
        _FieldRow(
          Icons.calendar_today_outlined,
          dateLabel,
          _dayName(date),
          () async {
            final selected = await _pickDate(context, diary, date);
            if (context.mounted && selected != null) onDate(selected);
          },
        ),
        const Divider(height: 1),
        _FieldRow(Icons.schedule, timeLabel, time.format(context), () async {
          final selected = await showTimePicker(
            context: context,
            initialTime: time,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(alwaysUse24HourFormat: true),
              child: child!,
            ),
          );
          if (context.mounted && selected != null) onTime(selected);
        }),
      ],
    ),
  );
}

class _EventEditor extends StatefulWidget {
  const _EventEditor(this.diary, {this.date, this.event});

  final Diary diary;
  final DateTime? date;
  final DiaryEvent? event;

  @override
  State<_EventEditor> createState() => _EventEditorState();
}

class _EventEditorState extends State<_EventEditor> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _title;
  late final TextEditingController _location;
  late DateTime _date;
  late DateTime _endDate;
  late TimeOfDay _start;
  late TimeOfDay _end;
  DateTime? _until;
  String? _labelId;
  String? _timeError;
  String? _untilError;
  int _repeat = 0;

  Diary get diary => widget.diary;
  DiaryEvent? get event => widget.event;

  @override
  void initState() {
    super.initState();
    _title = TextEditingController(text: event?.title);
    _location = TextEditingController(text: event?.location);
    _labelId = event?.labelId;
    final start = event == null ? null : diary.local(event!.start);
    final end = event == null ? null : diary.local(event!.end);
    _date = start == null ? (widget.date ?? diary.today) : dayOf(start);
    _endDate = end == null ? _date : dayOf(end);
    _start = start == null
        ? const TimeOfDay(hour: 9, minute: 0)
        : TimeOfDay.fromDateTime(start);
    _end = end == null
        ? const TimeOfDay(hour: 10, minute: 0)
        : TimeOfDay.fromDateTime(end);
  }

  @override
  void dispose() {
    _title.dispose();
    _location.dispose();
    super.dispose();
  }

  void _save() {
    final validText = _form.currentState!.validate();
    final selectedStart = diary.at(_date, _start.hour, _start.minute);
    final selectedEnd = diary.at(_endDate, _end.hour, _end.minute);
    final previous = event;
    // Editing text in a repeated local hour keeps the originally stored instant.
    final previousStart = previous == null ? null : diary.local(previous.start);
    final previousEnd = previous == null ? null : diary.local(previous.end);
    final start =
        previousStart != null &&
            dayOf(previousStart) == _date &&
            TimeOfDay.fromDateTime(previousStart) == _start
        ? previous!.start
        : selectedStart;
    final end =
        previousEnd != null &&
            dayOf(previousEnd) == _endDate &&
            TimeOfDay.fromDateTime(previousEnd) == _end
        ? previous!.end
        : selectedEnd;
    setState(() {
      _timeError = !end.isAfter(start)
          ? 'Окончание должно быть после начала'
          : end.difference(start) > const Duration(days: 1)
          ? 'Событие может длиться до 24 часов'
          : null;
      _untilError =
          _repeat != 0 &&
              (_until == null ||
                  _until!.isBefore(_date) ||
                  _until!.difference(_date).inDays > 365)
          ? 'Укажите последний день серии в пределах 366 дней'
          : null;
    });
    if (!validText || _timeError != null || _untilError != null) return;
    if (_trySave(
      context,
      () => diary.saveEvent(
        existing: event,
        title: _title.text,
        location: _location.text,
        start: start,
        end: end,
        labelId: _labelId,
        stepWeeks: _repeat,
        until: _until,
      ),
    )) {
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) => Form(
    key: _form,
    child: _Page(
      event == null ? 'Новое событие' : 'Изменить событие',
      [
        TextFormField(
          controller: _title,
          decoration: const InputDecoration(labelText: 'Название'),
          textCapitalization: TextCapitalization.sentences,
          textInputAction: TextInputAction.next,
          validator: (value) => _requiredText(value, 120, 'Введите название'),
        ),
        const SizedBox(height: 10),
        TextFormField(
          controller: _location,
          decoration: const InputDecoration(labelText: 'Место'),
          textCapitalization: TextCapitalization.sentences,
          validator: (value) => (value?.trim().runes.length ?? 0) > 200
              ? 'Максимум 200 символов'
              : null,
        ),
        const _Section('Начало'),
        _DateTimeFields(
          diary,
          date: _date,
          time: _start,
          dateLabel: 'Дата начала',
          timeLabel: 'Время начала',
          onDate: (date) => setState(() {
            _endDate = moveDay(date, _endDate.difference(_date).inDays);
            _date = date;
            _timeError = null;
          }),
          onTime: (time) => setState(() {
            _start = time;
            _timeError = null;
          }),
        ),
        const _Section('Окончание'),
        _DateTimeFields(
          diary,
          date: _endDate,
          time: _end,
          dateLabel: 'Дата окончания',
          timeLabel: 'Время окончания',
          onDate: (date) => setState(() {
            _endDate = date;
            _timeError = null;
          }),
          onTime: (time) => setState(() {
            _end = time;
            _timeError = null;
          }),
        ),
        if (_timeError != null) _FieldError(_timeError!),
        if (event == null) ...[
          const _Section('Повтор'),
          DropdownButtonFormField<int>(
            initialValue: _repeat,
            isExpanded: true,
            items: const [
              DropdownMenuItem(value: 0, child: Text('Без повтора')),
              DropdownMenuItem(value: 1, child: Text('Каждую неделю')),
              DropdownMenuItem(value: 2, child: Text('Раз в две недели')),
            ],
            onChanged: (value) {
              if (value != null) {
                setState(() {
                  _repeat = value;
                  _untilError = null;
                  _until ??= moveDay(_date, 28);
                });
              }
            },
          ),
          if (_repeat != 0) ...[
            const SizedBox(height: 8),
            _Panel(
              padding: EdgeInsets.zero,
              child: _FieldRow(
                Icons.event_repeat,
                'Последний день серии',
                _until == null ? 'Выбрать дату' : _dateLabel(_until!),
                () async {
                  final chosen = await _pickDate(
                    context,
                    diary,
                    _until ?? _date,
                  );
                  if (mounted && chosen != null) {
                    setState(() {
                      _until = chosen;
                      _untilError = null;
                    });
                  }
                },
              ),
            ),
            if (_until != null && !_until!.isBefore(_date))
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  List.generate(
                        4,
                        (index) => moveDay(_date, 7 * _repeat * index),
                      )
                      .where((date) => !date.isAfter(_until!))
                      .map(_dateLabel)
                      .join(' · '),
                  style: const TextStyle(color: _muted),
                ),
              ),
            if (_untilError != null) _FieldError(_untilError!),
          ],
        ] else if (event!.seriesId != null) ...[
          const SizedBox(height: 10),
          const Text(
            'Изменения применятся к этому событию серии.',
            style: TextStyle(color: _muted),
          ),
        ],
        const _Section('Метка'),
        _Panel(
          padding: EdgeInsets.zero,
          child: _FieldRow(
            Icons.label_outline,
            'Метка события',
            diary.label(_labelId)?.name ?? 'Без метки',
            () async {
              final selection = await _chooseLabel(context, diary, _labelId);
              if (mounted && selection != null) {
                setState(() => _labelId = selection.isEmpty ? null : selection);
              }
            },
          ),
        ),
      ],
      bottom: _Action(
        _repeat == 0 ? 'Сохранить событие' : 'Создать серию',
        Icons.check,
        _save,
      ),
    ),
  );
}

String _dateLabel(DateTime day) => DateFormat('d MMM yyyy', _ru).format(day);

class _FieldError extends StatelessWidget {
  const _FieldError(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
    child: Text(text, style: const TextStyle(color: _red)),
  );
}

Future<String?> _chooseLabel(
  BuildContext context,
  Diary diary,
  String? currentLabel,
) => showModalBottomSheet<String>(
  context: context,
  showDragHandle: true,
  builder: (context) => SafeArea(
    child: ListView(
      shrinkWrap: true,
      children: [
        ListTile(
          leading: const Icon(Icons.label_off_outlined),
          title: const Text('Без метки'),
          selected: currentLabel == null,
          onTap: () => Navigator.pop(context, ''),
        ),
        for (final label in diary.activeLabels)
          ListTile(
            leading: Icon(Icons.label, color: _palette(label.color).$1),
            title: Text(label.name),
            selected: currentLabel == label.id,
            onTap: () => Navigator.pop(context, label.id),
          ),
        if (diary.activeLabels.isEmpty)
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text('Создайте метку в разделе «Профиль → Метки».'),
          ),
      ],
    ),
  ),
);

class _EventDetails extends StatelessWidget {
  const _EventDetails(this.diary, this.id);

  final Diary diary;
  final String id;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: diary,
    builder: (context, _) {
      final item = diary.event(id);
      if (item == null) {
        return const _Page('Событие', [
          _Empty(Icons.event_busy, 'Событие удалено'),
        ]);
      }
      final label = diary.label(item.labelId);
      final notes = diary.notes.where((note) => note.eventId == id);
      final deadlines = diary.deadlines.where(
        (deadline) => deadline.eventId == id,
      );
      return _Page(
        'Подробности события',
        [
          Text(item.title, style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 12),
          _Panel(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                _FieldRow(
                  Icons.schedule,
                  'Время',
                  '${_dateTime(diary, item.start)} — ${_dateTime(diary, item.end)}',
                  null,
                ),
                if (item.location.isNotEmpty) ...[
                  const Divider(height: 1),
                  _FieldRow(Icons.place_outlined, 'Место', item.location, null),
                ],
                const Divider(height: 1),
                _FieldRow(
                  Icons.label_outline,
                  'Метка',
                  label == null
                      ? 'Выбрать метку'
                      : '${label.name}${label.archived ? ' (архив)' : ''}',
                  () async {
                    final selection = await _chooseLabel(
                      context,
                      diary,
                      item.labelId,
                    );
                    if (context.mounted && selection != null) {
                      _trySave(
                        context,
                        () => diary.setLabel(
                          item,
                          selection.isEmpty ? null : selection,
                        ),
                      );
                    }
                  },
                ),
                if (item.seriesId != null) ...[
                  const Divider(height: 1),
                  const _FieldRow(
                    Icons.repeat,
                    'Повторяющееся событие',
                    'Один экземпляр серии',
                    null,
                  ),
                ],
              ],
            ),
          ),
          _Section(
            'Задачи',
            trailing: IconButton(
              tooltip: 'Добавить срок',
              icon: const Icon(Icons.add),
              onPressed: () =>
                  _open(context, _DeadlineEditor(diary, eventId: id)),
            ),
          ),
          for (final deadline in deadlines)
            _Space(_DeadlineCard(diary, deadline)),
          if (deadlines.isEmpty)
            const _Empty(Icons.check_circle_outline, 'Нет сроков'),
          _Section(
            'Заметки',
            trailing: IconButton(
              tooltip: 'Добавить заметку события',
              icon: const Icon(Icons.add),
              onPressed: () => _open(context, _NoteEditor(diary, eventId: id)),
            ),
          ),
          for (final note in notes) _Space(_NoteCard(diary, note)),
          if (notes.isEmpty)
            const _Empty(Icons.description_outlined, 'Нет заметок'),
        ],
        actions: [
          IconButton(
            tooltip: 'Удалить событие',
            icon: const Icon(Icons.delete_outline),
            onPressed: () async {
              final confirmed = await _confirm(
                context,
                'Удалить событие?',
                'Заметки и дедлайны этого события также будут удалены.',
                'Удалить',
              );
              if (context.mounted && confirmed) {
                Navigator.pop(context);
                diary.removeEvent(id);
              }
            },
          ),
        ],
        bottom: _Action(
          'Изменить событие',
          Icons.edit_outlined,
          () => _open(context, _EventEditor(diary, event: item)),
        ),
      );
    },
  );
}

Future<void> _newDeadline(
  BuildContext context,
  Diary diary, {
  DateTime? date,
}) async {
  if (diary.events.isEmpty) {
    final create = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Сначала создайте событие'),
        content: const Text('Срок сохраняется в карточке занятия или встречи.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Закрыть'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Создать событие'),
          ),
        ],
      ),
    );
    if (!context.mounted || create != true) return;
    await _open(context, _EventEditor(diary, date: date));
    if (!context.mounted || diary.events.isEmpty) return;
  }
  await _open(context, _DeadlineEditor(diary, date: date));
}

Future<String?> _pickEvent(
  BuildContext context,
  Diary diary, {
  String? selected,
}) => _open<String>(context, _EventPicker(diary, selected));

class _EventPicker extends StatefulWidget {
  const _EventPicker(this.diary, this.selected);

  final Diary diary;
  final String? selected;

  @override
  State<_EventPicker> createState() => _EventPickerState();
}

class _EventPickerState extends State<_EventPicker> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final diary = widget.diary;
    final events = diary.events
        .where((event) => event.title.toLowerCase().contains(_query))
        .toList();
    return _Page('Выберите событие', [
      TextField(
        decoration: const InputDecoration(
          labelText: 'Найти событие',
          prefixIcon: Icon(Icons.search),
        ),
        onChanged: (value) =>
            setState(() => _query = value.trim().toLowerCase()),
      ),
      const SizedBox(height: 12),
      if (events.isEmpty) const _Empty(Icons.event_busy, 'Событий нет'),
      for (final event in events)
        _Space(
          _Panel(
            padding: EdgeInsets.zero,
            child: ListTile(
              selected: event.id == widget.selected,
              title: Text(event.title),
              subtitle: Text(_dateTime(diary, event.start)),
              onTap: () => Navigator.pop(context, event.id),
            ),
          ),
        ),
    ]);
  }
}

class _DeadlineEditor extends StatefulWidget {
  const _DeadlineEditor(this.diary, {this.eventId, this.item, this.date});

  final Diary diary;
  final String? eventId;
  final Deadline? item;
  final DateTime? date;

  @override
  State<_DeadlineEditor> createState() => _DeadlineEditorState();
}

class _DeadlineEditorState extends State<_DeadlineEditor> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _title;
  late final TextEditingController _minutes;
  late DateTime _date;
  late TimeOfDay _time;
  String? _eventId;
  String? _linkError;
  late ReminderMode _mode;

  Diary get diary => widget.diary;
  Deadline? get item => widget.item;

  @override
  void initState() {
    super.initState();
    _eventId = item?.eventId ?? widget.eventId;
    final due = item == null ? null : diary.local(item!.due);
    _date = due == null ? (widget.date ?? diary.today) : dayOf(due);
    _time = due == null
        ? const TimeOfDay(hour: 18, minute: 0)
        : TimeOfDay.fromDateTime(due);
    _mode = item?.mode ?? ReminderMode.inherited;
    _title = TextEditingController(text: item?.title);
    _minutes = TextEditingController(
      text: (item?.leadMinutes ?? diary.reminderMinutes).toString(),
    );
  }

  @override
  void dispose() {
    _title.dispose();
    _minutes.dispose();
    super.dispose();
  }

  void _save() {
    final valid = _form.currentState!.validate();
    setState(() => _linkError = _eventId == null ? 'Выберите событие' : null);
    if (!valid || _eventId == null) return;
    if (_trySave(
      context,
      () => diary.saveDeadline(
        existing: item,
        eventId: _eventId!,
        title: _title.text,
        due: diary.at(_date, _time.hour, _time.minute),
        mode: _mode,
        leadMinutes: int.tryParse(_minutes.text),
      ),
    )) {
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) => Form(
    key: _form,
    child: _Page(item == null ? 'Новая задача' : 'Изменить задачу', [
      TextFormField(
        controller: _title,
        decoration: const InputDecoration(labelText: 'Название'),
        textCapitalization: TextCapitalization.sentences,
        validator: (value) => _requiredText(value, 120, 'Введите название'),
      ),
      const _Section('Срок'),
      _DateTimeFields(
        diary,
        date: _date,
        time: _time,
        dateLabel: 'Дата срока',
        timeLabel: 'Время срока',
        onDate: (date) => setState(() => _date = date),
        onTime: (time) => setState(() => _time = time),
      ),
      const _Section('Связь с расписанием'),
      _Panel(
        padding: EdgeInsets.zero,
        child: _FieldRow(
          Icons.event_outlined,
          'Событие',
          diary.event(_eventId)?.title ?? 'Выбрать событие',
          item != null || widget.eventId != null
              ? null
              : () async {
                  final selected = await _pickEvent(
                    context,
                    diary,
                    selected: _eventId,
                  );
                  if (mounted && selected != null) {
                    setState(() {
                      _eventId = selected;
                      _linkError = null;
                    });
                  }
                },
        ),
      ),
      if (_linkError != null) _FieldError(_linkError!),
      const _Section('Напоминание'),
      if (diary.plus) ...[
        DropdownButtonFormField<ReminderMode>(
          initialValue: _mode,
          isExpanded: true,
          items: const [
            DropdownMenuItem(
              value: ReminderMode.inherited,
              child: Text('Как в профиле'),
            ),
            DropdownMenuItem(value: ReminderMode.off, child: Text('Выключено')),
            DropdownMenuItem(
              value: ReminderMode.custom,
              child: Text('Свой интервал'),
            ),
          ],
          onChanged: (value) {
            if (value != null) setState(() => _mode = value);
          },
        ),
        if (_mode == ReminderMode.custom) ...[
          const SizedBox(height: 8),
          _minutesField(_minutes),
        ],
      ] else
        const _Panel(
          child: Text('На Базовом тарифе действует общий интервал в 60 минут.'),
        ),
    ], bottom: _Action('Сохранить задачу', Icons.check, _save)),
  );
}

Widget _minutesField(TextEditingController controller) => TextFormField(
  controller: controller,
  decoration: const InputDecoration(labelText: 'За сколько минут напомнить'),
  keyboardType: TextInputType.number,
  inputFormatters: [
    FilteringTextInputFormatter.digitsOnly,
    LengthLimitingTextInputFormatter(5),
  ],
  validator: (value) {
    final amount = int.tryParse(value ?? '');
    return amount != null && amount >= 5 && amount <= 10080
        ? null
        : 'Введите число от 5 до 10 080';
  },
);

class _DeadlineDetails extends StatelessWidget {
  const _DeadlineDetails(this.diary, this.id);

  final Diary diary;
  final String id;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: diary,
    builder: (context, _) {
      final item = diary.deadline(id);
      if (item == null) {
        return const _Page('Задача', [
          _Empty(Icons.checklist, 'Задача удалена'),
        ]);
      }
      final event = diary.event(item.eventId);
      return _Page(
        'Подробности задачи',
        [
          Text(item.title, style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerLeft,
            child: _Tag(
              item.done
                  ? 'Завершена'
                  : diary.isOverdue(item)
                  ? 'Просрочена'
                  : 'В работе',
              item.done
                  ? LabelColor.green
                  : diary.isOverdue(item)
                  ? LabelColor.red
                  : LabelColor.blue,
            ),
          ),
          const SizedBox(height: 10),
          _Panel(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                _FieldRow(
                  Icons.schedule,
                  'Срок',
                  _dateTime(diary, item.due),
                  null,
                ),
                if (event != null) ...[
                  const Divider(height: 1),
                  _FieldRow(
                    Icons.event_outlined,
                    'Событие',
                    event.title,
                    () => _open(context, _EventDetails(diary, event.id)),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () =>
                _trySave(context, () => diary.toggleDeadline(item)),
            icon: Icon(item.done ? Icons.restore : Icons.check),
            label: Text(
              item.done ? 'Вернуть в работу' : 'Отметить выполненной',
            ),
          ),
        ],
        actions: [
          IconButton(
            tooltip: 'Удалить задачу',
            icon: const Icon(Icons.delete_outline),
            onPressed: () async {
              final confirmed = await _confirm(
                context,
                'Удалить задачу?',
                'Срок исчезнет из дневника.',
                'Удалить',
              );
              if (context.mounted && confirmed) {
                Navigator.pop(context);
                diary.removeDeadline(id);
              }
            },
          ),
        ],
        bottom: _Action(
          'Изменить задачу',
          Icons.edit_outlined,
          () => _open(context, _DeadlineEditor(diary, item: item)),
        ),
      );
    },
  );
}

enum _NoteLink { day, event }

class _NoteEditor extends StatefulWidget {
  const _NoteEditor(
    this.diary, {
    this.date,
    this.eventId,
    this.note,
    this.copy = false,
  });

  final Diary diary;
  final DateTime? date;
  final String? eventId;
  final DiaryNote? note;
  final bool copy;

  @override
  State<_NoteEditor> createState() => _NoteEditorState();
}

class _NoteEditorState extends State<_NoteEditor> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _text;
  late DateTime _date;
  late _NoteLink _kind;
  String? _eventId;
  String? _linkError;

  Diary get diary => widget.diary;
  DiaryNote? get existing => widget.copy ? null : widget.note;

  @override
  void initState() {
    super.initState();
    _date = widget.date ?? existing?.date ?? diary.today;
    _eventId = widget.eventId ?? existing?.eventId;
    _kind = _eventId == null ? _NoteLink.day : _NoteLink.event;
    _text = TextEditingController(text: widget.note?.text);
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _save() {
    final valid = _form.currentState!.validate();
    setState(
      () => _linkError = _kind == _NoteLink.event && _eventId == null
          ? 'Выберите событие'
          : null,
    );
    if (!valid || _linkError != null) return;
    if (_trySave(
      context,
      () => diary.saveNote(
        existing: existing,
        text: _text.text,
        date: _kind == _NoteLink.day ? _date : null,
        eventId: _kind == _NoteLink.event ? _eventId : null,
      ),
    )) {
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) => Form(
    key: _form,
    child: _Page(
      widget.copy
          ? 'Копировать заметку'
          : existing == null
          ? 'Новая заметка'
          : 'Изменить заметку',
      [
        TextFormField(
          controller: _text,
          readOnly: widget.copy,
          minLines: 5,
          maxLines: 12,
          decoration: const InputDecoration(
            labelText: 'Текст заметки',
            alignLabelWithHint: true,
          ),
          textCapitalization: TextCapitalization.sentences,
          validator: (value) =>
              _requiredText(value, 4000, 'Введите текст заметки'),
        ),
        const _Section('Привязка'),
        if (existing == null &&
            widget.eventId == null &&
            widget.date == null) ...[
          _Segments(
            const {_NoteLink.day: 'К дню', _NoteLink.event: 'К событию'},
            _kind,
            (kind) => setState(() {
              _kind = kind;
              _linkError = null;
            }),
          ),
          const SizedBox(height: 8),
        ],
        _Panel(
          padding: EdgeInsets.zero,
          child: _kind == _NoteLink.day
              ? _FieldRow(
                  Icons.calendar_today_outlined,
                  'День',
                  _dateLabel(_date),
                  existing != null || widget.date != null
                      ? null
                      : () async {
                          final date = await _pickDate(context, diary, _date);
                          if (mounted && date != null) {
                            setState(() => _date = date);
                          }
                        },
                )
              : _FieldRow(
                  Icons.event_outlined,
                  'Событие',
                  diary.event(_eventId)?.title ?? 'Выбрать событие',
                  existing != null || widget.eventId != null
                      ? null
                      : () async {
                          final selected = await _pickEvent(
                            context,
                            diary,
                            selected: _eventId,
                          );
                          if (mounted && selected != null) {
                            setState(() {
                              _eventId = selected;
                              _linkError = null;
                            });
                          }
                        },
                ),
        ),
        if (_linkError != null) _FieldError(_linkError!),
      ],
      bottom: _Action(
        widget.copy ? 'Создать копию' : 'Сохранить заметку',
        Icons.check,
        _save,
      ),
    ),
  );
}

class _NoteDetails extends StatelessWidget {
  const _NoteDetails(this.diary, this.id);

  final Diary diary;
  final String id;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: diary,
    builder: (context, _) {
      final note = diary.note(id);
      if (note == null) {
        return const _Page('Заметка', [
          _Empty(Icons.description_outlined, 'Заметка удалена'),
        ]);
      }
      final event = diary.event(note.eventId);
      return _Page(
        'Подробности заметки',
        [
          _Panel(
            child: SelectableText(
              note.text,
              style: Theme.of(context).textTheme.bodyLarge,
            ),
          ),
          const SizedBox(height: 10),
          _Panel(
            padding: EdgeInsets.zero,
            child: event != null
                ? _FieldRow(
                    Icons.event_outlined,
                    'Событие',
                    event.title,
                    () => _open(context, _EventDetails(diary, event.id)),
                  )
                : _FieldRow(
                    Icons.calendar_today_outlined,
                    'День',
                    _dateLabel(note.date!),
                    null,
                  ),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () =>
                _open(context, _NoteEditor(diary, note: note, copy: true)),
            icon: const Icon(Icons.copy_outlined),
            label: const Text('Копировать в другой день или событие'),
          ),
        ],
        actions: [
          IconButton(
            tooltip: 'Удалить заметку',
            icon: const Icon(Icons.delete_outline),
            onPressed: () async {
              final confirmed = await _confirm(
                context,
                'Удалить заметку?',
                'Запись исчезнет из дневника.',
                'Удалить',
              );
              if (context.mounted && confirmed) {
                Navigator.pop(context);
                diary.removeNote(id);
              }
            },
          ),
        ],
        bottom: _Action(
          'Изменить заметку',
          Icons.edit_outlined,
          () => _open(context, _NoteEditor(diary, note: note)),
        ),
      );
    },
  );
}

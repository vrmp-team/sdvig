part of 'main.dart';

enum _Tab { schedule, tasks, notes, stats }

enum _ScheduleMode { day, week }

enum _TaskScope { all, open, today, week, late, done }

enum _NoteScope { all, days, events }

enum _Period { week, month, year, custom }

enum _SearchScope { all, events, tasks, notes }

class _Home extends StatefulWidget {
  const _Home(this.diary, {super.key});

  final Diary diary;

  @override
  State<_Home> createState() => _HomeState();
}

class _HomeState extends State<_Home> {
  _Tab _tab = _Tab.schedule;
  _ScheduleMode _mode = _ScheduleMode.day;
  _TaskScope _taskScope = _TaskScope.all;
  _NoteScope _noteScope = _NoteScope.all;
  DateTime? _selectedDate;

  Diary get diary => widget.diary;
  DateTime get date => _selectedDate ?? diary.today;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      bottom: false,
      child: Column(
        children: [
          _headline(context),
          if (diary.storageError)
            const Padding(
              padding: EdgeInsets.all(8),
              child: Text(
                'Не удалось сохранить изменения на устройстве',
                style: TextStyle(color: _red),
              ),
            ),
          Expanded(
            child: switch (_tab) {
              _Tab.schedule => _schedule(context),
              _Tab.tasks => _tasks(context),
              _Tab.notes => _notes(context),
              _Tab.stats => _Statistics(diary),
            },
          ),
          if (_tab != _Tab.stats)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 5, 16, 8),
              child: switch (_tab) {
                _Tab.schedule => _Action(
                  'Добавить запись',
                  Icons.add,
                  () => _addEntry(context),
                ),
                _Tab.tasks => _Action(
                  'Добавить задачу',
                  Icons.add,
                  () => _newDeadline(context, diary),
                ),
                _Tab.notes => _Action(
                  'Добавить заметку',
                  Icons.add,
                  () => _open(context, _NoteEditor(diary)),
                ),
                _Tab.stats => const SizedBox.shrink(),
              },
            ),
        ],
      ),
    ),
    bottomNavigationBar: _Navigation(
      current: _tab,
      onSelect: (tab) => setState(() => _tab = tab),
    ),
  );

  Widget _headline(BuildContext context) {
    final (title, subtitle) = switch (_tab) {
      _Tab.schedule => ('Сдвиг', 'Расписание'),
      _Tab.tasks => ('Задачи', 'Сроки и дела по событиям'),
      _Tab.notes => ('Заметки', 'По дням и событиям'),
      _Tab.stats => ('Статистика', 'События по вашим меткам'),
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: Theme.of(context).textTheme.headlineMedium),
                const SizedBox(height: 1),
                Text(subtitle, style: const TextStyle(color: _muted)),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Поиск',
            icon: const Icon(Icons.search_rounded),
            onPressed: () => _open(context, _Search(diary)),
          ),
          IconButton(
            tooltip: 'Профиль',
            icon: const Icon(Icons.account_circle_outlined),
            onPressed: () => _open(context, _Profile(diary)),
          ),
        ],
      ),
    );
  }

  Widget _schedule(BuildContext context) {
    final startOfWeek = monday(date);
    final days = List.generate(7, (i) => moveDay(startOfWeek, i));
    final entries = diary.eventsBetween(date, date);
    final notes = diary.notes.where((item) => item.date == date).toList();
    final onToday = date == diary.today;
    final late = diary.deadlines.where(diary.isOverdue).take(5);
    final upcoming = diary.deadlines
        .where(
          (item) =>
              !item.done &&
              !diary.isOverdue(item) &&
              !dayOf(diary.local(item.due)).isAfter(moveDay(diary.today, 6)),
        )
        .take(5);
    return _List([
      _Segments(
        const {_ScheduleMode.day: 'День', _ScheduleMode.week: 'Неделя'},
        _mode,
        (mode) => setState(() => _mode = mode),
      ),
      const SizedBox(height: 12),
      _Panel(
        padding: const EdgeInsets.fromLTRB(8, 2, 8, 9),
        child: Column(
          children: [
            Row(
              children: [
                IconButton(
                  tooltip: 'Предыдущая неделя',
                  onPressed: () => _shiftWeek(-1),
                  icon: const Icon(Icons.chevron_left),
                ),
                Expanded(
                  child: Text(
                    '${_date(days.first)} — ${_date(days.last)}',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
                IconButton(
                  tooltip: 'Следующая неделя',
                  onPressed: () => _shiftWeek(1),
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
            Row(
              children: [
                for (final day in days)
                  Expanded(
                    child: _CalendarDay(
                      day,
                      selected: date == day,
                      today: day == diary.today,
                      onTap: () => setState(() {
                        _selectedDate = day;
                        _mode = _ScheduleMode.day;
                      }),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
      if (_mode == _ScheduleMode.day) ...[
        _Section(
          onToday ? 'События на сегодня' : _capitalize(_dayName(date)),
          trailing: onToday
              ? null
              : TextButton(
                  onPressed: () => setState(() => _selectedDate = null),
                  child: const Text('Сегодня'),
                ),
        ),
        if (entries.isEmpty)
          const _Empty(
            Icons.event_available_outlined,
            'Событий пока нет',
            'Добавьте занятие или встречу.',
          ),
        for (final item in entries) _Space(_EventCard(diary, item)),
        if (notes.isNotEmpty || !onToday) ...[
          _Section(
            'Заметки дня',
            trailing: IconButton(
              tooltip: 'Добавить заметку дня',
              icon: const Icon(Icons.add),
              onPressed: () => _open(context, _NoteEditor(diary, date: date)),
            ),
          ),
          if (notes.isEmpty)
            const _Empty(Icons.description_outlined, 'Заметок пока нет'),
          for (final item in notes) _Space(_NoteCard(diary, item)),
        ],
        if (onToday) ...[
          _Section(
            'Сроки',
            trailing: TextButton(
              onPressed: () => setState(() {
                _tab = _Tab.tasks;
                _taskScope = _TaskScope.open;
              }),
              child: const Text('Все сроки'),
            ),
          ),
          if (late.isEmpty && upcoming.isEmpty)
            const _Empty(Icons.check_circle_outline, 'Ближайших сроков нет'),
          if (late.isNotEmpty) ...[
            const _SmallHeading('Просроченные'),
            for (final item in late) _Space(_DeadlineCard(diary, item)),
          ],
          if (upcoming.isNotEmpty) ...[
            const _SmallHeading('Предстоящие'),
            for (final item in upcoming) _Space(_DeadlineCard(diary, item)),
          ],
        ],
      ] else ...[
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: () => setState(() => _selectedDate = null),
            child: const Text('Сегодня'),
          ),
        ),
        for (final day in days) ...[
          _Section(_capitalize(_dayName(day))),
          if (diary.eventsBetween(day, day).isEmpty)
            const _Empty(Icons.event_outlined, 'Нет событий'),
          for (final item in diary.eventsBetween(day, day))
            _Space(_EventCard(diary, item)),
        ],
      ],
    ], key: const PageStorageKey('schedule'));
  }

  void _shiftWeek(int direction) =>
      setState(() => _selectedDate = moveDay(date, 7 * direction));

  Future<void> _addEntry(BuildContext context) async {
    final choice = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(
                'Добавить запись',
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            ListTile(
              leading: const Icon(Icons.event_outlined),
              title: const Text('Событие'),
              onTap: () => Navigator.pop(context, 0),
            ),
            ListTile(
              leading: const Icon(Icons.check_circle_outline),
              title: const Text('Задачу'),
              onTap: () => Navigator.pop(context, 1),
            ),
            ListTile(
              leading: const Icon(Icons.description_outlined),
              title: const Text('Заметку дня'),
              onTap: () => Navigator.pop(context, 2),
            ),
          ],
        ),
      ),
    );
    if (!context.mounted) return;
    switch (choice) {
      case 0:
        await _open(context, _EventEditor(diary, date: date));
      case 1:
        await _newDeadline(context, diary, date: date);
      case 2:
        await _open(context, _NoteEditor(diary, date: date));
    }
  }

  Widget _tasks(BuildContext context) {
    final today = diary.today;
    final week = moveDay(today, 6);
    final filtered = diary.deadlines.where((item) {
      final due = dayOf(diary.local(item.due));
      return switch (_taskScope) {
        _TaskScope.all => true,
        _TaskScope.open => !item.done,
        _TaskScope.today => !item.done && due == today,
        _TaskScope.week =>
          !item.done && !due.isBefore(today) && !due.isAfter(week),
        _TaskScope.late => diary.isOverdue(item),
        _TaskScope.done => item.done,
      };
    }).toList();
    final late = filtered.where(diary.isOverdue);
    final current = filtered.where(
      (item) => !item.done && !diary.isOverdue(item),
    );
    final completed = filtered.where((item) => item.done);
    return _List([
      _Filters(
        const {
          _TaskScope.all: 'Все',
          _TaskScope.open: 'Открытые',
          _TaskScope.today: 'Сегодня',
          _TaskScope.week: 'На неделю',
          _TaskScope.late: 'Просроченные',
          _TaskScope.done: 'Завершённые',
        },
        _taskScope,
        (scope) => setState(() => _taskScope = scope),
      ),
      if (filtered.isEmpty) ...[
        const SizedBox(height: 14),
        const _Empty(Icons.checklist_rounded, 'Задач в этом списке нет'),
      ],
      if (late.isNotEmpty) ...[
        const _Section('Просроченные'),
        for (final item in late) _Space(_DeadlineCard(diary, item)),
      ],
      if (current.isNotEmpty) ...[
        const _Section('В работе'),
        for (final item in current) _Space(_DeadlineCard(diary, item)),
      ],
      if (completed.isNotEmpty) ...[
        const _Section('Завершённые'),
        for (final item in completed) _Space(_DeadlineCard(diary, item)),
      ],
    ], key: const PageStorageKey('tasks'));
  }

  Widget _notes(BuildContext context) {
    final filtered = diary.notes
        .where(
          (item) => switch (_noteScope) {
            _NoteScope.all => true,
            _NoteScope.days => item.date != null,
            _NoteScope.events => item.eventId != null,
          },
        )
        .toList();
    return _List([
      _Segments(
        const {
          _NoteScope.all: 'Все',
          _NoteScope.days: 'По дням',
          _NoteScope.events: 'К событиям',
        },
        _noteScope,
        (scope) => setState(() => _noteScope = scope),
      ),
      const SizedBox(height: 14),
      if (filtered.isEmpty)
        const _Empty(Icons.description_outlined, 'Заметок пока нет'),
      for (final item in filtered) _Space(_NoteCard(diary, item)),
    ], key: const PageStorageKey('notes'));
  }
}

class _Navigation extends StatelessWidget {
  const _Navigation({required this.current, required this.onSelect});

  final _Tab current;
  final ValueChanged<_Tab> onSelect;

  static const _items = {
    _Tab.schedule: (Icons.calendar_month_outlined, 'Расписание'),
    _Tab.tasks: (Icons.check_circle_outline, 'Задачи'),
    _Tab.notes: (Icons.description_outlined, 'Заметки'),
    _Tab.stats: (Icons.bar_chart_rounded, 'Статистика'),
  };

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white,
    child: SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Divider(height: 1, thickness: 1),
          Row(
            children: [
              for (final item in _items.entries)
                Expanded(
                  child: Semantics(
                    selected: item.key == current,
                    button: true,
                    label: item.value.$2,
                    onTap: () => onSelect(item.key),
                    excludeSemantics: true,
                    child: InkWell(
                      onTap: () => onSelect(item.key),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: 7,
                          horizontal: 3,
                        ),
                        child: Column(
                          children: [
                            Container(
                              width: 48,
                              height: 28,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: item.key == current
                                    ? _lightBlue
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Icon(
                                item.value.$1,
                                size: 20,
                                color: item.key == current ? _blue : _muted,
                              ),
                            ),
                            const SizedBox(height: 3),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                item.value.$2,
                                maxLines: 1,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: item.key == current ? _blue : _muted,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    ),
  );
}

class _CalendarDay extends StatelessWidget {
  const _CalendarDay(
    this.date, {
    required this.selected,
    required this.today,
    required this.onTap,
  });

  final DateTime date;
  final bool selected;
  final bool today;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: selected,
    label: _dayName(date),
    button: true,
    onTap: onTap,
    excludeSemantics: true,
    child: Material(
      color: selected ? _blue : (today ? _lightBlue : Colors.transparent),
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 7),
          child: Column(
            children: [
              Text(
                DateFormat('EE', _ru).format(date),
                style: TextStyle(
                  fontSize: 11,
                  color: selected ? Colors.white : _muted,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                '${date.day}',
                style: TextStyle(
                  color: selected ? Colors.white : _ink,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _Filters<T> extends StatelessWidget {
  const _Filters(this.options, this.value, this.onSelect);

  final Map<T, String> options;
  final T value;
  final ValueChanged<T> onSelect;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: Row(
      children: [
        for (final entry in options.entries)
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: ChoiceChip(
              label: Text(entry.value),
              selected: entry.key == value,
              showCheckmark: false,
              selectedColor: _lightBlue,
              backgroundColor: Colors.white,
              side: BorderSide(color: entry.key == value ? _lightBlue : _line),
              onSelected: (_) => onSelect(entry.key),
            ),
          ),
      ],
    ),
  );
}

class _Space extends StatelessWidget {
  const _Space(this.child);

  final Widget child;

  @override
  Widget build(BuildContext context) =>
      Padding(padding: const EdgeInsets.only(bottom: 8), child: child);
}

class _SmallHeading extends StatelessWidget {
  const _SmallHeading(this.title);

  final String title;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text(
      title,
      style: const TextStyle(color: _muted, fontWeight: FontWeight.w600),
    ),
  );
}

class _EventCard extends StatelessWidget {
  const _EventCard(this.diary, this.event);

  final Diary diary;
  final DiaryEvent event;

  @override
  Widget build(BuildContext context) {
    final label = diary.label(event.labelId);
    final start = diary.local(event.start);
    final end = diary.local(event.end);
    final endText = dayOf(end) == dayOf(start)
        ? _time(end)
        : '${_date(end)}, ${_time(end)}';
    final accent = label == null ? _blue : _palette(label.color).$1;
    return _Panel(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      onTap: () => _open(context, _EventDetails(diary, event.id)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 3,
            height: 40,
            margin: const EdgeInsets.only(top: 2, right: 10),
            decoration: BoxDecoration(
              color: accent,
              borderRadius: BorderRadius.circular(6),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${_time(start)} – $endText',
                  style: const TextStyle(color: _muted, fontSize: 12),
                ),
                const SizedBox(height: 3),
                Text(
                  event.title,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                if (event.location.isNotEmpty)
                  Text(event.location, style: const TextStyle(color: _muted)),
                if (label != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 5),
                    child: _Tag(label.name, label.color),
                  ),
              ],
            ),
          ),
          if (event.seriesId != null)
            const Padding(
              padding: EdgeInsets.only(left: 6),
              child: Icon(Icons.repeat, color: _muted, size: 17),
            ),
          const Icon(Icons.chevron_right, color: _muted, size: 19),
        ],
      ),
    );
  }
}

class _DeadlineCard extends StatelessWidget {
  const _DeadlineCard(this.diary, this.item);

  final Diary diary;
  final Deadline item;

  @override
  Widget build(BuildContext context) {
    final late = diary.isOverdue(item);
    return _Panel(
      padding: const EdgeInsets.fromLTRB(0, 4, 9, 4),
      onTap: () => _open(context, _DeadlineDetails(diary, item.id)),
      child: Row(
        children: [
          Checkbox(
            value: item.done,
            semanticLabel: item.done
                ? 'Вернуть в работу'
                : 'Отметить выполненной',
            onChanged: (_) =>
                _trySave(context, () => diary.toggleDeadline(item)),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      decoration: item.done ? TextDecoration.lineThrough : null,
                    ),
                  ),
                  Text(
                    _dateTime(diary, item.due),
                    style: TextStyle(color: late ? _red : _muted, fontSize: 12),
                  ),
                  if (diary.event(item.eventId) case final event?)
                    Text(
                      event.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: _muted, fontSize: 12),
                    ),
                ],
              ),
            ),
          ),
          const Icon(Icons.chevron_right, color: _muted, size: 18),
        ],
      ),
    );
  }
}

class _NoteCard extends StatelessWidget {
  const _NoteCard(this.diary, this.note);

  final Diary diary;
  final DiaryNote note;

  @override
  Widget build(BuildContext context) => _Panel(
    onTap: () => _open(context, _NoteDetails(diary, note.id)),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          note.text,
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.titleSmall,
        ),
        const SizedBox(height: 6),
        Align(
          alignment: Alignment.centerLeft,
          child: _Tag(
            note.date == null
                ? (diary.event(note.eventId)?.title ?? 'К событию')
                : _date(note.date!),
            note.date == null ? LabelColor.blue : LabelColor.gray,
          ),
        ),
      ],
    ),
  );
}

class _Statistics extends StatefulWidget {
  const _Statistics(this.diary);

  final Diary diary;

  @override
  State<_Statistics> createState() => _StatisticsState();
}

class _StatisticsState extends State<_Statistics> {
  _Period _period = _Period.week;
  DateTimeRange? _custom;
  String? _labelId;
  bool _exporting = false;

  Diary get diary => widget.diary;

  @override
  Widget build(BuildContext context) {
    final today = diary.today;
    final period = diary.plus ? _period : _Period.week;
    final (from, to) = switch (period) {
      _Period.week => (monday(today), moveDay(monday(today), 6)),
      _Period.month => (
        DateTime.utc(today.year, today.month),
        DateTime.utc(today.year, today.month + 1, 0),
      ),
      _Period.year => (
        DateTime.utc(today.year),
        DateTime.utc(today.year, 12, 31),
      ),
      _Period.custom => (dayOf(_custom!.start), dayOf(_custom!.end)),
    };
    final results = diary.report(from, to, labelId: _labelId);
    final total = results.values.fold(0, (a, b) => a + b);
    final counts = List.filled(
      period == _Period.week ? 7 : (period == _Period.year ? 12 : 6),
      0,
    );
    final length = to.difference(from).inDays + 1;
    for (final item in diary.eventsBetween(from, to)) {
      if (item.labelId == null ||
          (_labelId != null && item.labelId != _labelId)) {
        continue;
      }
      final date = dayOf(diary.local(item.start));
      final index = switch (period) {
        _Period.week => date.weekday - 1,
        _Period.year => date.month - 1,
        _ => date.difference(from).inDays * counts.length ~/ length,
      };
      counts[index]++;
    }
    return _List([
      _Segments(
        const {
          _Period.week: 'Неделя',
          _Period.month: 'Месяц',
          _Period.year: 'Год',
        },
        period,
        (period) => _choosePeriod(context, period),
      ),
      Row(
        children: [
          Expanded(
            child: Text(
              '${_date(from)} — ${_date(to)}',
              style: const TextStyle(color: _muted),
            ),
          ),
          IconButton(
            tooltip: 'Выбрать период',
            onPressed: () => _choosePeriod(context, _Period.custom),
            icon: const Icon(Icons.date_range_outlined),
          ),
          IconButton(
            tooltip: 'Фильтр по метке',
            onPressed: () => _pickReportLabel(context),
            icon: const Icon(Icons.tune_rounded),
          ),
        ],
      ),
      _Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'События с метками',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            Text('$total', style: Theme.of(context).textTheme.headlineMedium),
            const SizedBox(height: 8),
            _ReportBars(counts, week: period == _Period.week),
          ],
        ),
      ),
      _Section('Подсчёт по меткам'),
      if (diary.label(_labelId) case final label?)
        _Space(
          Align(
            alignment: Alignment.centerLeft,
            child: InputChip(
              label: Text(label.name),
              onDeleted: () => setState(() => _labelId = null),
            ),
          ),
        ),
      if (results.isEmpty)
        const _Empty(Icons.bar_chart_rounded, 'За этот период меток нет'),
      if (results.isNotEmpty)
        _Panel(
          child: Column(
            children: [
              for (final entry in results.entries)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Row(
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: _palette(entry.key.color).$1,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 9),
                      Expanded(child: Text(entry.key.name)),
                      Text(
                        '${entry.value}',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      const SizedBox(height: 12),
      OutlinedButton.icon(
        onPressed: _exporting ? null : () => _export(context, from, to),
        icon: Icon(
          diary.plus ? Icons.file_download_outlined : Icons.lock_outline,
        ),
        label: const Text('Выгрузить CSV'),
      ),
    ], key: const PageStorageKey('statistics'));
  }

  Future<void> _choosePeriod(BuildContext context, _Period period) async {
    if (period != _Period.week && !diary.plus) {
      await _open(context, _Plans(diary));
      if (!mounted || !diary.plus) return;
    }
    if (period == _Period.custom) {
      if (!context.mounted) return;
      final selected = await showDateRangePicker(
        context: context,
        firstDate: _firstDate,
        lastDate: _lastDate,
        initialDateRange: _custom,
        currentDate: diary.today,
      );
      if (!mounted || !context.mounted || selected == null) return;
      if (dayOf(selected.end).difference(dayOf(selected.start)).inDays > 365) {
        _message(context, 'Период может включать до 366 дней');
        return;
      }
      _custom = selected;
    }
    if (mounted) setState(() => _period = period);
  }

  Future<void> _pickReportLabel(BuildContext context) async {
    final selected = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            ListTile(
              title: const Text('Все метки'),
              selected: _labelId == null,
              onTap: () => Navigator.pop(context, ''),
            ),
            for (final label in diary.labels)
              ListTile(
                title: Text(label.name),
                selected: _labelId == label.id,
                onTap: () => Navigator.pop(context, label.id),
              ),
          ],
        ),
      ),
    );
    if (mounted && selected != null) {
      setState(() => _labelId = selected.isEmpty ? null : selected);
    }
  }

  Future<void> _export(BuildContext context, DateTime from, DateTime to) async {
    if (!diary.plus) {
      await _open(context, _Plans(diary));
      return;
    }
    setState(() => _exporting = true);
    try {
      final csv = diary.exportReport(from, to, labelId: _labelId);
      final saved = await _channels.invokeMethod<bool>('saveCsv', {
        'name': 'sdvig-${dateKey(from)}.csv',
        'bytes': Uint8List.fromList(utf8.encode(csv)),
      });
      if (context.mounted && saved == true) _message(context, 'Отчёт сохранён');
    } on PlatformException {
      if (context.mounted) _message(context, 'Не удалось сохранить отчёт');
    } on MissingPluginException {
      if (context.mounted) {
        _message(context, 'Сохранение файла доступно на Android');
      }
    } on DiaryError catch (error) {
      if (context.mounted) _message(context, error.message);
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }
}

class _ReportBars extends StatelessWidget {
  const _ReportBars(this.counts, {required this.week});

  final List<int> counts;
  final bool week;

  @override
  Widget build(BuildContext context) {
    final maxCount = counts.fold(1, math.max);
    const weekdays = ['Пн', 'Вт', 'Ср', 'Чт', 'Пт', 'Сб', 'Вс'];
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (var index = 0; index < counts.length; index++)
          Expanded(
            child: Semantics(
              label: '${week ? weekdays[index] : index + 1}: ${counts[index]}',
              excludeSemantics: true,
              child: Column(
                children: [
                  Container(
                    width: 13,
                    height: math.max(3.0, 54 * counts[index] / maxCount),
                    decoration: BoxDecoration(
                      color: counts[index] == maxCount ? _blue : _lightBlue,
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(4),
                      ),
                    ),
                  ),
                  if (week)
                    Text(
                      weekdays[index],
                      style: const TextStyle(fontSize: 11, color: _muted),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _Search extends StatefulWidget {
  const _Search(this.diary);

  final Diary diary;

  @override
  State<_Search> createState() => _SearchState();
}

class _SearchState extends State<_Search> {
  String _query = '';
  _SearchScope _scope = _SearchScope.all;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.diary,
    builder: (context, _) {
      final diary = widget.diary;
      final query = _query.trim().toLowerCase();
      bool contains(String value) => value.toLowerCase().contains(query);
      final events = _scope == _SearchScope.all || _scope == _SearchScope.events
          ? diary.events.where(
              (item) => contains('${item.title} ${item.location}'),
            )
          : <DiaryEvent>[];
      final tasks = _scope == _SearchScope.all || _scope == _SearchScope.tasks
          ? diary.deadlines.where((item) => contains(item.title))
          : <Deadline>[];
      final notes = _scope == _SearchScope.all || _scope == _SearchScope.notes
          ? diary.notes.where((item) => contains(item.text))
          : <DiaryNote>[];
      return _Page('Поиск', [
        TextField(
          autofocus: true,
          decoration: const InputDecoration(
            hintText: 'Событие, задача или заметка',
            prefixIcon: Icon(Icons.search),
          ),
          onChanged: (value) => setState(() => _query = value),
        ),
        const SizedBox(height: 8),
        _Filters(
          const {
            _SearchScope.all: 'Все',
            _SearchScope.events: 'События',
            _SearchScope.tasks: 'Задачи',
            _SearchScope.notes: 'Заметки',
          },
          _scope,
          (scope) => setState(() => _scope = scope),
        ),
        if (query.isEmpty) ...[
          const SizedBox(height: 12),
          const _Empty(
            Icons.search,
            'Введите запрос',
            'Можно искать по названию, месту или тексту.',
          ),
        ] else if (events.isEmpty && tasks.isEmpty && notes.isEmpty) ...[
          const SizedBox(height: 12),
          const _Empty(Icons.search_off, 'Ничего не найдено'),
        ] else ...[
          if (events.isNotEmpty) const _Section('События'),
          for (final event in events) _Space(_EventCard(diary, event)),
          if (tasks.isNotEmpty) const _Section('Задачи'),
          for (final task in tasks) _Space(_DeadlineCard(diary, task)),
          if (notes.isNotEmpty) const _Section('Заметки'),
          for (final note in notes) _Space(_NoteCard(diary, note)),
        ],
      ]);
    },
  );
}

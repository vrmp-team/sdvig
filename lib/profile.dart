part of 'main.dart';

class _Profile extends StatelessWidget {
  const _Profile(this.diary);

  final Diary diary;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: diary,
    builder: (context, _) {
      final email = diary.email;
      if (email == null) return const SizedBox.shrink();
      return _Page('Профиль', [
        _Panel(
          child: Row(
            children: [
              const _IconTile(Icons.person_outline),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(email, style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 4),
                    _Tag(diary.plus ? 'Плюс' : 'Базовый'),
                  ],
                ),
              ),
            ],
          ),
        ),
        const _Section('Дневник'),
        _Panel(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              _FieldRow(
                Icons.label_outline,
                'Метки',
                'Активные и архивные',
                () => _open(context, _Labels(diary)),
              ),
              const Divider(height: 1),
              _FieldRow(
                Icons.notifications_none,
                'Напоминания',
                diary.reminders ? 'Включены в профиле' : 'Выключены',
                () => _open(context, _Reminders(diary)),
              ),
              const Divider(height: 1),
              _FieldRow(Icons.public, 'Часовой пояс', diary.zone, () async {
                final chosen = await _open<String>(context, _TimeZones(diary));
                if (context.mounted && chosen != null) diary.changeZone(chosen);
              }),
              const Divider(height: 1),
              _FieldRow(
                Icons.workspace_premium_outlined,
                'Тариф',
                diary.plus ? 'Плюс' : 'Базовый',
                () => _open(context, _Plans(diary)),
              ),
            ],
          ),
        ),
        const _Section('Аккаунт'),
        _Panel(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.logout),
                title: const Text('Выйти'),
                onTap: () {
                  Navigator.pop(context);
                  diary.signOut();
                },
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.delete_outline, color: _red),
                title: const Text(
                  'Удалить аккаунт',
                  style: TextStyle(color: _red),
                ),
                onTap: () async {
                  final confirmed = await _confirm(
                    context,
                    'Удалить аккаунт?',
                    'Дневник и все его записи будут удалены с этого устройства.',
                    'Удалить',
                  );
                  if (context.mounted && confirmed) {
                    Navigator.pop(context);
                    diary.deleteAccount();
                  }
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        const Text(
          'Локальная сборка · данные хранятся на устройстве',
          style: TextStyle(color: _muted),
        ),
      ]);
    },
  );
}

class _Labels extends StatelessWidget {
  const _Labels(this.diary);

  final Diary diary;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: diary,
    builder: (context, _) {
      final archived = diary.labels.where((label) => label.archived).toList();
      return _Page(
        'Метки',
        [
          _Section(
            'Активные',
            trailing: _Tag(
              diary.plus
                  ? '${diary.activeLabels.length}'
                  : '${diary.activeLabels.length} из 5',
            ),
          ),
          if (diary.activeLabels.isEmpty)
            const _Empty(
              Icons.label_outline,
              'Создайте первую метку',
              'Например, «Посетил» или «Под вопросом».',
            ),
          for (final item in diary.activeLabels)
            _Space(_labelCard(context, item)),
          if (archived.isNotEmpty) ...[
            const _Section('Архив'),
            for (final item in archived) _Space(_labelCard(context, item)),
          ],
        ],
        bottom: _Action(
          'Добавить метку',
          Icons.add,
          () => _open(context, _LabelEditor(diary)),
        ),
      );
    },
  );

  Widget _labelCard(BuildContext context, DiaryLabel label) => _Panel(
    padding: EdgeInsets.zero,
    child: ListTile(
      leading: _IconTile(
        Icons.label_outline,
        color: _palette(label.color).$1,
        background: _palette(label.color).$2,
      ),
      title: Text(label.name),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => _open(context, _LabelEditor(diary, label: label)),
    ),
  );
}

class _LabelEditor extends StatefulWidget {
  const _LabelEditor(this.diary, {this.label});

  final Diary diary;
  final DiaryLabel? label;

  @override
  State<_LabelEditor> createState() => _LabelEditorState();
}

class _LabelEditorState extends State<_LabelEditor> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _name;
  late LabelColor _color;

  static const _names = {
    LabelColor.green: 'Зелёный',
    LabelColor.amber: 'Янтарный',
    LabelColor.red: 'Красный',
    LabelColor.blue: 'Синий',
    LabelColor.gray: 'Серый',
  };

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.label?.name);
    _color = widget.label?.color ?? LabelColor.blue;
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _save(bool archived) {
    if (!_form.currentState!.validate()) return;
    if (_trySave(
      context,
      () => widget.diary.saveLabel(
        existing: widget.label,
        name: _name.text,
        color: _color,
        archived: archived,
      ),
    )) {
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final label = widget.label;
    return Form(
      key: _form,
      child: _Page(
        label == null ? 'Новая метка' : 'Изменить метку',
        [
          TextFormField(
            controller: _name,
            decoration: const InputDecoration(labelText: 'Название'),
            textCapitalization: TextCapitalization.sentences,
            validator: (value) => _requiredText(value, 32, 'Введите название'),
          ),
          const _Section('Цвет'),
          Wrap(
            spacing: 7,
            runSpacing: 4,
            children: [
              for (final item in _names.entries)
                ChoiceChip(
                  label: Text(item.value),
                  selected: _color == item.key,
                  avatar: CircleAvatar(backgroundColor: _palette(item.key).$1),
                  selectedColor: _palette(item.key).$2,
                  onSelected: (_) => setState(() => _color = item.key),
                ),
            ],
          ),
          if (label != null) ...[
            const SizedBox(height: 14),
            OutlinedButton.icon(
              onPressed: () => _save(!label.archived),
              icon: Icon(
                label.archived
                    ? Icons.unarchive_outlined
                    : Icons.archive_outlined,
              ),
              label: Text(label.archived ? 'Восстановить метку' : 'В архив'),
            ),
          ],
        ],
        bottom: _Action(
          'Сохранить метку',
          Icons.check,
          () => _save(label?.archived ?? false),
        ),
      ),
    );
  }
}

class _TimeZones extends StatefulWidget {
  const _TimeZones(this.diary);

  final Diary diary;

  @override
  State<_TimeZones> createState() => _TimeZonesState();
}

class _TimeZonesState extends State<_TimeZones> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final zones = widget.diary.zones
        .where(
          (zone) => zone.toLowerCase().replaceAll('_', ' ').contains(_query),
        )
        .toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Часовой пояс')),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: TextField(
                decoration: const InputDecoration(
                  labelText: 'Поиск по названию',
                  hintText: 'Asia/Novosibirsk',
                  prefixIcon: Icon(Icons.search),
                ),
                onChanged: (value) => setState(
                  () =>
                      _query = value.trim().toLowerCase().replaceAll('_', ' '),
                ),
              ),
            ),
            Expanded(
              child: ListView.builder(
                itemCount: zones.length,
                itemBuilder: (context, index) {
                  final zone = zones[index];
                  final selected = widget.diary.zone == zone;
                  return ListTile(
                    selected: selected,
                    title: Text(zone.replaceAll('_', ' ')),
                    trailing: selected ? const Icon(Icons.check) : null,
                    onTap: () => Navigator.pop(context, zone),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Reminders extends StatefulWidget {
  const _Reminders(this.diary);

  final Diary diary;

  @override
  State<_Reminders> createState() => _RemindersState();
}

class _RemindersState extends State<_Reminders> {
  final _form = GlobalKey<FormState>();
  late bool _enabled;
  late final TextEditingController _minutes;

  @override
  void initState() {
    super.initState();
    _enabled = widget.diary.reminders;
    _minutes = TextEditingController(text: '${widget.diary.reminderMinutes}');
  }

  @override
  void dispose() {
    _minutes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Form(
    key: _form,
    child: _Page(
      'Напоминания',
      [
        _Panel(
          padding: EdgeInsets.zero,
          child: SwitchListTile(
            title: const Text('Напоминать о сроках'),
            value: _enabled,
            onChanged: (value) => setState(() => _enabled = value),
          ),
        ),
        const SizedBox(height: 10),
        if (widget.diary.plus)
          _minutesField(_minutes)
        else
          const _Panel(
            child: Text('Стандартное напоминание — за 60 минут до срока.'),
          ),
        const SizedBox(height: 10),
        const _Empty(
          Icons.notifications_off_outlined,
          'Push недоступен',
          'Настройки сохраняются в дневнике. Для доставки нужен сервер и Firebase Cloud Messaging.',
        ),
      ],
      bottom: _Action('Сохранить настройки', Icons.check, () {
        if (!_form.currentState!.validate()) return;
        widget.diary.saveReminders(_enabled, int.tryParse(_minutes.text) ?? 60);
        Navigator.pop(context);
      }),
    ),
  );
}

class _Plans extends StatefulWidget {
  const _Plans(this.diary);

  final Diary diary;

  @override
  State<_Plans> createState() => _PlansState();
}

class _PlansState extends State<_Plans> {
  bool _annual = false;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.diary,
    builder: (context, _) {
      final diary = widget.diary;
      return _Page(
        'Тариф',
        [
          _Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Базовый', style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 6),
                const Text(
                  'Расписание и повторы, 5 активных меток, 50 заметок и 30 открытых сроков. Сводка за текущую неделю.',
                ),
                if (!diary.plus)
                  const Padding(
                    padding: EdgeInsets.only(top: 8),
                    child: _Tag('Текущий тариф'),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Плюс', style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 6),
                const Text(
                  'Снятие лимитов, отчёт за свой период до 366 дней, выгрузка CSV и гибкие напоминания.',
                ),
                if (diary.plus) ...[
                  const SizedBox(height: 8),
                  _Tag(
                    'Действует до ${_dateLabel(diary.local(diary.plusUntil!))}',
                    LabelColor.green,
                  ),
                ],
              ],
            ),
          ),
          const _Section('Период'),
          _Segments(
            const {false: '149 ₽ / месяц', true: '1 490 ₽ / год'},
            _annual,
            (value) => setState(() => _annual = value),
          ),
          const SizedBox(height: 10),
          const Text(
            'В локальной сборке можно проверить Плюс без оплаты.',
            style: TextStyle(color: _muted),
          ),
        ],
        bottom: _Action(
          diary.plus ? 'Продлить демо-Плюс' : 'Подключить демо-Плюс',
          Icons.workspace_premium_outlined,
          () {
            diary.activateDemoPlus(year: _annual);
            _message(context, 'Демо-Плюс активен');
          },
        ),
      );
    },
  );
}

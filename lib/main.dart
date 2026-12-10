import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tz;

import 'diary.dart';

part 'overview.dart';
part 'editors.dart';
part 'profile.dart';

const _blue = Color(0xff315fcb);
const _ink = Color(0xff202734);
const _muted = Color(0xff626d80);
const _canvas = Color(0xfff5f6f9);
const _line = Color(0xffe6e9f1);
const _lightBlue = Color(0xffebf0fd);
const _red = Color(0xffa73138);
const _ru = 'ru';
const _channels = MethodChannel('ru.vrmp.sdvig/files');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  tz.initializeTimeZones();
  await initializeDateFormatting(_ru);
  try {
    String? deviceZone;
    try {
      deviceZone = await _channels.invokeMethod<String>('deviceZone');
    } on MissingPluginException {
      deviceZone = null;
    }
    final diary = Diary(
      await SharedPreferences.getInstance(),
      deviceZone: deviceZone,
    );
    runApp(SdvigApp(diary: diary));
  } catch (_) {
    runApp(
      const MaterialApp(
        home: Scaffold(
          body: Center(child: Text('Не удалось открыть хранилище дневника')),
        ),
      ),
    );
  }
}

class SdvigApp extends StatelessWidget {
  const SdvigApp({super.key, required this.diary});

  final Diary diary;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Сдвиг',
    debugShowCheckedModeBanner: false,
    locale: const Locale(_ru),
    supportedLocales: const [Locale(_ru)],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: _blue).copyWith(
        primary: _blue,
        onPrimary: Colors.white,
        primaryContainer: _lightBlue,
        onPrimaryContainer: _blue,
        surface: Colors.white,
        onSurface: _ink,
        onSurfaceVariant: _muted,
        outline: _line,
        error: _red,
      ),
      useMaterial3: true,
      scaffoldBackgroundColor: _canvas,
      dividerColor: _line,
      appBarTheme: const AppBarTheme(
        backgroundColor: _canvas,
        surfaceTintColor: Colors.transparent,
        foregroundColor: _ink,
        centerTitle: false,
      ),
      textTheme: const TextTheme(
        headlineMedium: TextStyle(
          fontSize: 32,
          fontWeight: FontWeight.w800,
          letterSpacing: -1,
        ),
        headlineSmall: TextStyle(
          fontSize: 24,
          fontWeight: FontWeight.w800,
          letterSpacing: -.45,
        ),
        titleLarge: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
        titleMedium: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        bodyMedium: TextStyle(fontSize: 14, height: 1.35),
      ).apply(bodyColor: _ink, displayColor: _ink),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(13),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, 48),
          side: const BorderSide(color: _line),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(13),
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(13),
          borderSide: const BorderSide(color: _line),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(13),
          borderSide: const BorderSide(color: _line),
        ),
      ),
    ),
    home: ListenableBuilder(
      listenable: diary,
      builder: (context, _) => diary.email == null
          ? _SignIn(diary)
          : _Home(diary, key: ValueKey(diary.email)),
    ),
  );
}

String _time(DateTime date) => DateFormat('HH:mm', _ru).format(date);
String _date(DateTime date) => DateFormat('d MMMM', _ru).format(date);
String _dayName(DateTime date) => DateFormat('EEEE, d MMMM', _ru).format(date);
String _capitalize(String value) =>
    value.isEmpty ? value : value[0].toUpperCase() + value.substring(1);
String _dateTime(Diary diary, DateTime moment) {
  final date = diary.local(moment);
  return '${_date(date)}, ${_time(date)}';
}

Future<T?> _open<T>(BuildContext context, Widget page) =>
    Navigator.of(context).push(MaterialPageRoute<T>(builder: (_) => page));

void _message(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

bool _trySave(BuildContext context, VoidCallback save) {
  try {
    save();
    return true;
  } on DiaryError catch (error) {
    _message(context, error.message);
    return false;
  }
}

Future<bool> _confirm(
  BuildContext context,
  String title,
  String detail,
  String action,
) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(detail),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Отмена'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: _red),
            child: Text(action),
          ),
        ],
      ),
    ) ??
    false;

class _SignIn extends StatefulWidget {
  const _SignIn(this.diary);

  final Diary diary;

  @override
  State<_SignIn> createState() => _SignInState();
}

class _SignInState extends State<_SignIn> {
  final _email = TextEditingController();
  final _code = TextEditingController();
  String? _demoCode;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    super.dispose();
  }

  void _submit() {
    try {
      if (_demoCode == null) {
        final code = widget.diary.requestCode(_email.text);
        setState(() {
          _demoCode = code;
          _error = null;
        });
      } else {
        widget.diary.verifyCode(_code.text);
      }
    } on DiaryError catch (error) {
      setState(() => _error = error.message);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Align(alignment: Alignment.centerLeft, child: _AppMark()),
                const SizedBox(height: 22),
                Text(
                  'Сдвиг',
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                const SizedBox(height: 6),
                const Text(
                  'Личное расписание, задачи и заметки',
                  style: TextStyle(color: _muted),
                ),
                const SizedBox(height: 30),
                if (_demoCode == null)
                  TextField(
                    key: const ValueKey('email'),
                    controller: _email,
                    decoration: InputDecoration(
                      labelText: 'Электронная почта',
                      errorText: _error,
                    ),
                    keyboardType: TextInputType.emailAddress,
                    textInputAction: TextInputAction.go,
                    autocorrect: false,
                    onSubmitted: (_) => _submit(),
                  )
                else ...[
                  _Panel(
                    child: Text(
                      'Код для локального входа: $_demoCode\nПисьмо в этой сборке не отправляется.',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    key: const ValueKey('code'),
                    controller: _code,
                    autofocus: true,
                    decoration: InputDecoration(
                      labelText: 'Шестизначный код',
                      errorText: _error,
                    ),
                    keyboardType: TextInputType.number,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(6),
                    ],
                    onSubmitted: (_) => _submit(),
                  ),
                ],
                const SizedBox(height: 14),
                FilledButton(
                  onPressed: _submit,
                  child: Text(_demoCode == null ? 'Получить код' : 'Войти'),
                ),
                const SizedBox(height: 8),
                if (_demoCode == null)
                  OutlinedButton(
                    onPressed: widget.diary.openDemo,
                    child: const Text('Открыть демодневник'),
                  )
                else
                  TextButton(
                    onPressed: () => setState(() {
                      _code.clear();
                      _demoCode = _error = null;
                    }),
                    child: const Text('Изменить почту или запросить новый код'),
                  ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class _AppMark extends StatelessWidget {
  const _AppMark();

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: _blue,
      borderRadius: BorderRadius.circular(17),
    ),
    child: const Padding(
      padding: EdgeInsets.all(14),
      child: Icon(Icons.calendar_month_rounded, color: Colors.white, size: 31),
    ),
  );
}

class _Panel extends StatelessWidget {
  const _Panel({
    required this.child,
    this.padding = const EdgeInsets.all(14),
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(14),
      side: const BorderSide(color: _line),
    ),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(padding: padding, child: child),
    ),
  );
}

class _Empty extends StatelessWidget {
  const _Empty(this.icon, this.title, [this.detail]);

  final IconData icon;
  final String title;
  final String? detail;

  @override
  Widget build(BuildContext context) => _Panel(
    child: Row(
      children: [
        _IconTile(icon),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Theme.of(context).textTheme.titleMedium),
              if (detail != null) ...[
                const SizedBox(height: 3),
                Text(detail!, style: const TextStyle(color: _muted)),
              ],
            ],
          ),
        ),
      ],
    ),
  );
}

class _IconTile extends StatelessWidget {
  const _IconTile(
    this.icon, {
    this.color = _blue,
    this.background = _lightBlue,
  });

  final IconData icon;
  final Color color;
  final Color background;

  @override
  Widget build(BuildContext context) => Container(
    width: 40,
    height: 40,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(11),
    ),
    child: Icon(icon, size: 21, color: color),
  );
}

(Color, Color) _palette(LabelColor color) => switch (color) {
  LabelColor.green => (const Color(0xff1d694d), const Color(0xffe7f5eb)),
  LabelColor.amber => (const Color(0xff8a4c13), const Color(0xfffbefd9)),
  LabelColor.red => (const Color(0xffa73138), const Color(0xfffce9eb)),
  LabelColor.blue => (_blue, _lightBlue),
  LabelColor.gray => (_muted, const Color(0xffeef0f4)),
};

class _Tag extends StatelessWidget {
  const _Tag(this.text, [this.color = LabelColor.blue]);

  final String text;
  final LabelColor color;

  @override
  Widget build(BuildContext context) {
    final (ink, background) = _palette(color);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        child: Text(
          text,
          style: TextStyle(
            color: ink,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section(this.title, {this.trailing});

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 18, bottom: 8),
    child: Row(
      children: [
        Expanded(
          child: Text(title, style: Theme.of(context).textTheme.titleMedium),
        ),
        ?trailing,
      ],
    ),
  );
}

class _Action extends StatelessWidget {
  const _Action(this.title, this.icon, this.onPressed);

  final String title;
  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    child: FilledButton.icon(
      onPressed: onPressed,
      icon: Icon(icon),
      label: Text(title, textAlign: TextAlign.center),
    ),
  );
}

class _Page extends StatelessWidget {
  const _Page(
    this.title,
    this.children, {
    this.actions = const [],
    this.bottom,
  });

  final String title;
  final List<Widget> children;
  final List<Widget> actions;
  final Widget? bottom;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(title, maxLines: 2), actions: actions),
    body: SafeArea(top: false, bottom: bottom == null, child: _List(children)),
    bottomNavigationBar: bottom == null
        ? null
        : SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: bottom,
            ),
          ),
  );
}

class _List extends StatelessWidget {
  const _List(this.children, {super.key});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
    children: children,
  );
}

class _Segments<T> extends StatelessWidget {
  const _Segments(this.options, this.value, this.onSelected);

  final Map<T, String> options;
  final T value;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(3),
    decoration: BoxDecoration(
      color: const Color(0xffebedf3),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      children: [
        for (final option in options.entries)
          Expanded(
            child: Semantics(
              selected: value == option.key,
              child: Material(
                color: value == option.key ? Colors.white : Colors.transparent,
                borderRadius: BorderRadius.circular(9),
                child: InkWell(
                  borderRadius: BorderRadius.circular(9),
                  onTap: () => onSelected(option.key),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 5,
                        ),
                        child: Text(
                          option.value,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: value == option.key ? _blue : _muted,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:table_calendar/table_calendar.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import 'package:video_player/video_player.dart';

final notif = FlutterLocalNotificationsPlugin();
const r12 = 12.0; // زاوية الاستدارة الموحدة — بأسلوب iPhone

AndroidFlutterLocalNotificationsPlugin? get _androidNotif =>
    notif.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();

// ==================== السمات الخمس ====================
class AppTheme {
  final String name;
  final ThemeMode mode;
  final Color primary;
  final Color secondary;
  final Color accent;
  final Color background;
  final Color surface;
  final Color textPrimary;
  final Color textSecondary;

  const AppTheme({
    required this.name,
    required this.mode,
    required this.primary,
    required this.secondary,
    required this.accent,
    required this.background,
    required this.surface,
    required this.textPrimary,
    required this.textSecondary,
  });
}

class AppThemes {
  static const seaViolet = AppTheme(
    name: 'البحر البنفسجي',
    mode: ThemeMode.light,
    primary: Color(0xFFFF33E2),
    secondary: Color(0xFF190B28),
    accent: Color(0xFFB347D9),
    background: Color(0xFFF5F0F7),
    surface: Color(0xFFFFFFFF),
    textPrimary: Color(0xFF190B28),
    textSecondary: Color(0xFF6B5B73),
  );

  static const azureOcean = AppTheme(
    name: 'المحيط اللازوردي',
    mode: ThemeMode.light,
    primary: Color(0xFF00B4D8),
    secondary: Color(0xFF0077B6),
    accent: Color(0xFF90E0EF),
    background: Color(0xFFF0F9FC),
    surface: Color(0xFFFFFFFF),
    textPrimary: Color(0xFF023047),
    textSecondary: Color(0xFF5C7A8A),
  );

  static const violetLightning = AppTheme(
    name: 'البرق البنفسجي',
    mode: ThemeMode.dark,
    primary: Color(0xFF9D4EDD),
    secondary: Color(0xFF10002B),
    accent: Color(0xFFE0AAFF),
    background: Color(0xFF0D001A),
    surface: Color(0xFF1A0B2E),
    textPrimary: Color(0xFFF5EBFF),
    textSecondary: Color(0xFFB8A9C9),
  );

  static const blackGold = AppTheme(
    name: 'الأسود والذهبي',
    mode: ThemeMode.dark,
    primary: Color(0xFFFFD700),
    secondary: Color(0xFF0A0A0A),
    accent: Color(0xFFFFA500),
    background: Color(0xFF000000),
    surface: Color(0xFF1A1A1A),
    textPrimary: Color(0xFFFFF8DC),
    textSecondary: Color(0xFFB8B08A),
  );

  static const whiteGold = AppTheme(
    name: 'الأبيض والذهبي',
    mode: ThemeMode.light,
    primary: Color(0xFFD4AF37),
    secondary: Color(0xFF1A1A1A),
    accent: Color(0xFFF4E4BC),
    background: Color(0xFFFFFCF5),
    surface: Color(0xFFFFFFFF),
    textPrimary: Color(0xFF1A1A1A),
    textSecondary: Color(0xFF8C7A3F),
  );

  static const List<AppTheme> all = [
    blackGold, whiteGold, seaViolet, azureOcean, violetLightning,
  ];

  static AppTheme byName(String name) =>
      all.firstWhere((t) => t.name == name, orElse: () => blackGold);
}

// ==================== الإشعارات ====================
Future<void> initNotif() async {
  tzdata.initializeTimeZones();
  tz.setLocalLocation(tz.UTC);
  const android = AndroidInitializationSettings('@mipmap/ic_launcher');
  const ios = DarwinInitializationSettings(
    requestAlertPermission: true,
    requestBadgePermission: true,
    requestSoundPermission: true,
  );
  await notif.initialize(const InitializationSettings(
    android: android,
    iOS: ios,
  ));
  await _androidNotif?.requestNotificationsPermission();
  if (!(await _androidNotif?.canScheduleExactNotifications() ?? true)) {
    await _androidNotif?.requestExactAlarmsPermission();
  }
}

Future<bool> scheduleAlarm(int id, String title, DateTime when,
    {bool silent = false, String body = ''}) async {
  if (!when.isAfter(DateTime.now())) return false;
  final canExact = await _androidNotif?.canScheduleExactNotifications() ?? true;
  await notif.zonedSchedule(
    id,
    title,
    body,
    tz.TZDateTime.from(when, tz.UTC),
    NotificationDetails(
      android: AndroidNotificationDetails(
        silent ? 'silent' : 'alarm',
        silent ? 'تنبيهات صامتة' : 'تنبيهات صوتية',
        importance: silent ? Importance.low : Importance.max,
        priority: silent ? Priority.low : Priority.high,
        playSound: !silent,
        enableVibration: !silent,
      ),
      iOS: DarwinNotificationDetails(
        presentSound: !silent,
        presentAlert: true,
        presentBadge: true,
      ),
    ),
    androidScheduleMode: canExact
        ? AndroidScheduleMode.exactAllowWhileIdle
        : AndroidScheduleMode.inexactAllowWhileIdle,
    uiLocalNotificationDateInterpretation:
        UILocalNotificationDateInterpretation.absoluteTime,
  );
  return true;
}

Future<void> cancelAlarm(int id) => notif.cancel(id);

// ==================== النماذج ====================
class Attachment {
  final String type; // image | video | audio | drawing
  final String path;
  Attachment({required this.type, required this.path});

  Map<String, dynamic> toJson() => {'type': type, 'path': path};
  static Attachment fromJson(Map<String, dynamic> j) =>
      Attachment(type: j['type'] as String, path: j['path'] as String);
}

class Entry {
  int id;
  String date; // yyyy-MM-dd
  String time; // HH:mm
  String kind; // مهمة | هدف | موعد
  String title;
  String note;
  List<Attachment> attachments;
  bool done;

  Entry({
    required this.id,
    required this.date,
    required this.time,
    required this.kind,
    required this.title,
    this.note = '',
    this.attachments = const [],
    this.done = false,
  });

  DateTime get dateTime => DateTime.parse('$date $time');

  Map<String, dynamic> toJson() => {
        'id': id,
        'date': date,
        'time': time,
        'kind': kind,
        'title': title,
        'note': note,
        'attachments': attachments.map((a) => a.toJson()).toList(),
        'done': done,
      };

  static Entry fromJson(Map<String, dynamic> j) => Entry(
        id: j['id'] as int,
        date: j['date'] as String,
        time: j['time'] as String,
        kind: j['kind'] as String,
        title: j['title'] as String,
        note: j['note'] as String? ?? '',
        attachments: ((j['attachments'] as List?) ?? [])
            .map((a) => Attachment.fromJson(a as Map<String, dynamic>))
            .toList(),
        done: j['done'] as bool? ?? false,
      );
}

class Task {
  int id;
  String title;
  DateTime when;
  bool muted;
  Task({required this.id, required this.title, required this.when, this.muted = false});

  Map<String, dynamic> toJson() =>
      {'id': id, 'title': title, 'when': when.toIso8601String(), 'muted': muted};

  static Task fromJson(Map<String, dynamic> j) => Task(
        id: j['id'] as int,
        title: j['title'] as String,
        when: DateTime.parse(j['when'] as String),
        muted: j['muted'] as bool? ?? false,
      );
}

class Note {
  int id;
  String title;
  String content;
  String mood;
  DateTime createdAt;
  Note({
    required this.id,
    required this.title,
    required this.content,
    this.mood = '',
    required this.createdAt,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'content': content,
        'mood': mood,
        'createdAt': createdAt.toIso8601String(),
      };

  static Note fromJson(Map<String, dynamic> j) => Note(
        id: j['id'] as int,
        title: j['title'] as String,
        content: j['content'] as String,
        mood: j['mood'] as String? ?? '',
        createdAt: DateTime.parse(j['createdAt'] as String),
      );
}

// ==================== التطبيق ====================
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('ar');
  await initNotif();
  runApp(const PhenixaApp());
}

class PhenixaApp extends StatefulWidget {
  const PhenixaApp({super.key});
  @override
  State<PhenixaApp> createState() => _PhenixaAppState();
}

class _PhenixaAppState extends State<PhenixaApp> {
  AppTheme _theme = AppThemes.blackGold;

  @override
  void initState() {
    super.initState();
    _loadTheme();
  }

  Future<void> _loadTheme() async {
    final prefs = await SharedPreferences.getInstance();
    final name = prefs.getString('phenixa_theme') ?? AppThemes.blackGold.name;
    setState(() => _theme = AppThemes.byName(name));
  }

  Future<void> _saveTheme(String name) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('phenixa_theme', name);
    setState(() => _theme = AppThemes.byName(name));
  }

  ThemeData _buildTheme(AppTheme t) {
    final isDark = t.mode == ThemeMode.dark;
    return ThemeData(
      useMaterial3: true,
      brightness: isDark ? Brightness.dark : Brightness.light,
      colorScheme: ColorScheme(
        brightness: isDark ? Brightness.dark : Brightness.light,
        primary: t.primary,
        onPrimary: isDark ? Colors.black : Colors.white,
        secondary: t.secondary,
        onSecondary: Colors.white,
        surface: t.surface,
        onSurface: t.textPrimary,
        error: Colors.red,
        onError: Colors.white,
      ),
      scaffoldBackgroundColor: t.background,
      cardColor: t.surface,
      splashColor: t.primary.withOpacity(0.1),
      textTheme: TextTheme(
        bodyLarge: TextStyle(color: t.textPrimary),
        bodyMedium: TextStyle(color: t.textPrimary),
        bodySmall: TextStyle(color: t.textSecondary),
        titleLarge: TextStyle(color: t.textPrimary, fontWeight: FontWeight.bold),
        titleMedium: TextStyle(color: t.textPrimary),
      ),
      cardTheme: CardTheme(
        color: t.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(r12),
        ),
        elevation: isDark ? 0 : 1,
      ),
      dialogTheme: DialogTheme(
        backgroundColor: t.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(r12),
        ),
        titleTextStyle: TextStyle(
            color: t.textPrimary, fontSize: 20, fontWeight: FontWeight.bold),
        contentTextStyle: TextStyle(color: t.textPrimary),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: t.primary,
        foregroundColor: isDark ? Colors.black : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(r12),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: t.surface,
        indicatorColor: t.primary.withOpacity(0.2),
        labelTextStyle: MaterialStateProperty.all(
          TextStyle(color: t.textPrimary, fontSize: 12),
        ),
        iconTheme: MaterialStateProperty.resolveWith((states) {
          if (states.contains(MaterialState.selected)) {
            return IconThemeData(color: t.primary);
          }
          return IconThemeData(color: t.textSecondary);
        }),
      ),
      inputDecorationTheme: InputDecorationTheme(
        labelStyle: TextStyle(color: t.textSecondary),
        hintStyle: TextStyle(color: t.textSecondary),
        filled: true,
        fillColor: t.background,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(r12),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(r12),
          borderSide: BorderSide(color: t.primary, width: 2),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'PHENIXA Notes',
        debugShowCheckedModeBanner: false,
        locale: const Locale('ar'),
        supportedLocales: const [Locale('ar')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        theme: _buildTheme(_theme),
        home: HomePage(theme: _theme, onThemeChange: _saveTheme),
      );
}

// ==================== الصفحة الرئيسية ====================
class HomePage extends StatefulWidget {
  final AppTheme theme;
  final Future<void> Function(String) onThemeChange;
  const HomePage({super.key, required this.theme, required this.onThemeChange});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int tab = 0;
  List<Entry> entries = [];
  List<Task> tasks = [];
  List<Note> notes = [];
  int preReminderDays = 2;
  int _nextId = 1;

  @override
  void initState() {
    super.initState();
    loadAll();
  }

  Future<void> loadAll() async {
    final prefs = await SharedPreferences.getInstance();
    preReminderDays = prefs.getInt('phenixa_predays') ?? 2;

    entries = _loadList(prefs, 'phenixa_entries', Entry.fromJson);
    tasks = _loadList(prefs, 'phenixa_tasks', Task.fromJson);
    notes = _loadList(prefs, 'phenixa_notes', Note.fromJson);

    for (final e in entries) {
  if (e.id >= _nextId) _nextId = e.id + 1;
}

for (final t in tasks) {
  if (t.id >= _nextId) _nextId = t.id + 1;
}

for (final n in notes) {
  if (n.id >= _nextId) _nextId = n.id + 1;
}
    if (mounted) setState(() {});
  }

  List<T> _loadList<T>(SharedPreferences prefs, String key, T Function(Map<String, dynamic>) fromJson) {
    final saved = prefs.getStringList(key) ?? [];
    final list = <T>[];
    for (final s in saved) {
      try {
        list.add(fromJson(json.decode(s) as Map<String, dynamic>));
      } catch (_) {}
    }
    return list;
  }

  Future<void> _save(String key, List items) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
        key, items.map((e) => json.encode(e.toJson())).toList());
  }

  Future<void> saveEntries() => _save('phenixa_entries', entries);
  Future<void> saveTasks() => _save('phenixa_tasks', tasks);
  Future<void> saveNotes() => _save('phenixa_notes', notes);

  Future<void> setPreReminderDays(int days) async {
    preReminderDays = days;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('phenixa_predays', days);
    if (mounted) setState(() {});
  }

  // ---- إدارة المواعيد ----
  int _entryNotifBase(int entryId) => 100000 + entryId * 10;

  Future<void> scheduleEntryAlarms(Entry e) async {
    final dt = e.dateTime;
    final base = _entryNotifBase(e.id);
    await scheduleAlarm(
      base,
      '${e.kind}: ${e.title}',
      dt,
      body: 'حان وقت ${e.kind}ك',
    );
    if (e.kind == 'موعد') {
      final pre = DateTime(dt.year, dt.month, dt.day - preReminderDays, 9, 0);
      await scheduleAlarm(
        base + 1,
        'تذكير مسبق: ${e.title}',
        pre,
        body: 'موعدك بعد $preReminderDays يوم',
      );
    }
  }

  Future<void> cancelEntryAlarms(Entry e) async {
    final base = _entryNotifBase(e.id);
    await cancelAlarm(base);
    await cancelAlarm(base + 1);
  }

  Future<void> addEntry(Entry e) async {
    e.id = _nextId++;
    entries.add(e);
    await scheduleEntryAlarms(e);
    await saveEntries();
    if (mounted) setState(() {});
  }

  Future<void> toggleEntryDone(Entry e) async {
    e.done = !e.done;
    if (e.done) {
      await cancelEntryAlarms(e);
    } else {
      await scheduleEntryAlarms(e);
    }
    await saveEntries();
    if (mounted) setState(() {});
  }

  Future<void> deleteEntry(Entry e) async {
    await cancelEntryAlarms(e);
    entries.remove(e);
    await saveEntries();
    if (mounted) setState(() {});
  }

  // ---- إدارة المنبهات ----
  Future<bool> addTask(String title, DateTime when, {bool silent = false}) async {
    final t = Task(id: _nextId, title: title, when: when, muted: silent);
    final ok = await scheduleAlarm(
      t.id,
      silent ? title : 'تذكير: $title',
      when,
      silent: silent,
      body: silent ? '' : 'حان وقت: $title',
    );
    if (!ok) return false;
    _nextId++;
    tasks.add(t);
    await saveTasks();
    if (mounted) setState(() {});
    return true;
  }

  Future<void> toggleMute(Task t) async {
    t.muted = !t.muted;
    if (t.muted) {
      await cancelAlarm(t.id);
    } else {
      await scheduleAlarm(t.id, 'تذكير: ${t.title}', t.when, body: 'حان وقت: ${t.title}');
    }
    await saveTasks();
    if (mounted) setState(() {});
  }

  Future<void> deleteTask(Task t) async {
    await cancelAlarm(t.id);
    tasks.remove(t);
    await saveTasks();
    if (mounted) setState(() {});
  }

  Future<void> muteAll() async {
    await notif.cancelAll();
    for (final t in tasks) {
      t.muted = true;
    }
    await saveTasks();
    if (mounted) setState(() {});
  }

  // ---- المذكرات ----
  Future<void> addNote(String title, String content, String mood) async {
    notes.add(Note(
      id: _nextId++,
      title: title,
      content: content,
      mood: mood,
      createdAt: DateTime.now(),
    ));
    await saveNotes();
    if (mounted) setState(() {});
  }

  Future<void> updateNote(Note n) async {
    await saveNotes();
    if (mounted) setState(() {});
  }

  Future<void> deleteNote(Note n) async {
    notes.remove(n);
    await saveNotes();
    if (mounted) setState(() {});
  }

  // ---- النسخ الاحتياطي ----
  Future<String> exportBackup() async {
    final data = {
      'entries': entries.map((e) => e.toJson()).toList(),
      'tasks': tasks.map((t) => t.toJson()).toList(),
      'notes': notes.map((n) => n.toJson()).toList(),
    };
    final dir = await getApplicationDocumentsDirectory();
    final file = File('${dir.path}/phenixa_backup.json');
    await file.writeAsString(json.encode(data));
    return file.path;
  }

  Future<void> importBackup() async {
    final dir = await getApplicationDocumentsDirectory();
    final file = File('${dir.path}/phenixa_backup.json');
    if (!await file.exists()) return;
    final data = json.decode(await file.readAsString()) as Map<String, dynamic>;
    entries = ((data['entries'] as List?) ?? [])
        .map((e) => Entry.fromJson(e as Map<String, dynamic>))
        .toList();
    tasks = ((data['tasks'] as List?) ?? [])
        .map((t) => Task.fromJson(t as Map<String, dynamic>))
        .toList();
    notes = ((data['notes'] as List?) ?? [])
        .map((n) => Note.fromJson(n as Map<String, dynamic>))
        .toList();
    await saveEntries();
    await saveTasks();
    await saveNotes();
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final screens = [
      CalendarTab(
        entries: entries,
        theme: widget.theme,
        onAdd: addEntry,
        onToggleDone: toggleEntryDone,
        onDelete: deleteEntry,
      ),
      TasksTab(
        tasks: tasks,
        theme: widget.theme,
        onAdd: addTask,
        onMute: toggleMute,
        onDelete: deleteTask,
      ),
      DiaryTab(
        notes: notes,
        theme: widget.theme,
        onAdd: addNote,
        onUpdate: updateNote,
        onDelete: deleteNote,
      ),
      FionaTab(
        entries: entries,
        tasks: tasks,
        preReminderDays: preReminderDays,
        theme: widget.theme,
      ),
      SettingsTab(
        theme: widget.theme,
        onThemeChange: widget.onThemeChange,
        onMuteAll: muteAll,
        preReminderDays: preReminderDays,
        onPreReminderChange: setPreReminderDays,
        onExport: exportBackup,
        onImport: importBackup,
      ),
    ];
    return Scaffold(
      body: screens[tab],
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (i) => setState(() => tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.calendar_month), label: 'التقويم'),
          NavigationDestination(icon: Icon(Icons.alarm), label: 'المنبهات'),
          NavigationDestination(icon: Icon(Icons.menu_book), label: 'المذكرات'),
          NavigationDestination(icon: Icon(Icons.auto_awesome), label: 'فيونا'),
          NavigationDestination(icon: Icon(Icons.settings), label: 'الإعدادات'),
        ],
      ),
    );
  }
}

// ==================== تبويب التقويم ====================
class CalendarTab extends StatefulWidget {
  final List<Entry> entries;
  final AppTheme theme;
  final Future<void> Function(Entry) onAdd;
  final Future<void> Function(Entry) onToggleDone;
  final Future<void> Function(Entry) onDelete;
  const CalendarTab({
    super.key,
    required this.entries,
    required this.theme,
    required this.onAdd,
    required this.onToggleDone,
    required this.onDelete,
  });

  @override
  State<CalendarTab> createState() => _CalendarTabState();
}

class _CalendarTabState extends State<CalendarTab> {
  DateTime _focusedDay = DateTime.now();
  DateTime? _selectedDay;
  CalendarFormat _format = CalendarFormat.month;

  static String _dayKey(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Map<String, List<Entry>> get _byDay {
    final map = <String, List<Entry>>{};
    for (final e in widget.entries) {
      map.putIfAbsent(e.date, () => []).add(e);
    }
    for (final list in map.values) {
      list.sort((a, b) => a.time.compareTo(b.time));
    }
    return map;
  }

  Color _kindColor(String kind) {
    switch (kind) {
      case 'هدف':
        return Colors.teal;
      case 'موعد':
        return widget.theme.primary;
      default:
        return Colors.orange;
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.theme;
    final selected = _selectedDay ?? DateTime.now();
    final key = _dayKey(selected);
    final dayEntries = _byDay[key] ?? [];
    final todayKey = _dayKey(DateTime.now());
    final todayList = _byDay[todayKey] ?? [];
    final doneCount = todayList.where((e) => e.done).length;

    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton(
        onPressed: () => AddEntryDialog.show(context, selected, widget.onAdd),
        tooltip: 'موعد جديد',
        child: const Icon(Icons.add),
      ),
      body: SafeArea(
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'دفتر المواعيد',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: t.textPrimary,
                ),
              ),
              if (todayList.isNotEmpty)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: t.primary.withOpacity(0.15),
                    borderRadius: BorderRadius.circular(r12),
                  ),
                  child: Text(
                    'إنجاز اليوم: $doneCount/${todayList.length}',
                    style: TextStyle(color: t.primary, fontSize: 13),
                  ),
                ),
            ],
          ),
        ),
        TableCalendar<Entry>(
          locale: 'ar',
          focusedDay: _focusedDay,
          firstDay: DateTime(2020),
          lastDay: DateTime(2035),
          calendarFormat: _format,
          selectedDayPredicate: (d) => isSameDay(d, _selectedDay),
          eventLoader: (d) => _byDay[_dayKey(d)] ?? [],
          onDaySelected: (selectedDay, focusedDay) {
            setState(() {
              _selectedDay = selectedDay;
              _focusedDay = focusedDay;
            });
          },
          onFormatChanged: (f) => setState(() => _format = f),
          calendarStyle: CalendarStyle(
            selectedDecoration: BoxDecoration(
              color: t.primary,
              borderRadius: BorderRadius.circular(r12),
            ),
            todayDecoration: BoxDecoration(
              color: t.primary.withOpacity(0.3),
              borderRadius: BorderRadius.circular(r12),
            ),
            defaultDecoration: BoxDecoration(
              borderRadius: BorderRadius.circular(r12),
            ),
            weekendDecoration: BoxDecoration(
              borderRadius: BorderRadius.circular(r12),
            ),
            markerDecoration: BoxDecoration(
              color: t.accent,
              shape: BoxShape.circle,
            ),
            defaultTextStyle: TextStyle(color: t.textPrimary),
            weekendTextStyle: TextStyle(color: t.textSecondary),
          ),
          headerStyle: HeaderStyle(
            titleTextStyle: TextStyle(
              color: t.textPrimary,
              fontSize: 17,
              fontWeight: FontWeight.bold,
            ),
            formatButtonDecoration: BoxDecoration(
              color: t.primary.withOpacity(0.15),
              borderRadius: BorderRadius.circular(r12),
            ),
            formatButtonTextStyle: TextStyle(color: t.primary),
            leftChevronIcon: Icon(Icons.chevron_left, color: t.textSecondary),
            rightChevronIcon: Icon(Icons.chevron_right, color: t.textSecondary),
          ),
          daysOfWeekStyle: DaysOfWeekStyle(
            weekdayStyle: TextStyle(color: t.textSecondary),
            weekendStyle: TextStyle(color: t.textSecondary),
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: dayEntries.isEmpty
              ? Center(
                  child: Text(
                    'لا توجد مواعيد في هذا اليوم.\nاضغط + لإضافة موعد',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: t.textSecondary),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.only(bottom: 88),
                  itemCount: dayEntries.length,
                  itemBuilder: (_, i) {
                    final e = dayEntries[i];
                    return Card(
                      margin: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 3),
                      child: ListTile(
                        leading: Container(
                          width: 10,
                          height: 40,
                          decoration: BoxDecoration(
                            color: _kindColor(e.kind),
                            borderRadius: BorderRadius.circular(5),
                          ),
                        ),
                        title: Text(
                          e.title,
                          style: TextStyle(
                            color: t.textPrimary,
                            fontWeight: FontWeight.bold,
                            decoration: e.done
                                ? TextDecoration.lineThrough
                                : null,
                          ),
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${e.kind} • ${e.time}',
                              style: TextStyle(color: _kindColor(e.kind)),
                            ),
                            if (e.note.isNotEmpty)
                              Text(
                                e.note,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(color: t.textSecondary),
                              ),
                            if (e.attachments.isNotEmpty)
                              Wrap(
                                spacing: 4,
                                children: e.attachments
                                    .map((a) => _attachmentChip(a, t))
                                    .toList(),
                              ),
                          ],
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Checkbox(
                              value: e.done,
                              activeColor: t.primary,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(4),
                              ),
                              onChanged: (_) => widget.onToggleDone(e),
                            ),
                            IconButton(
                              icon: Icon(Icons.delete,
                                  color: Colors.red[300], size: 20),
                              onPressed: () => widget.onDelete(e),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ]),
      ),
    );
  }

  Widget _attachmentChip(Attachment a, AppTheme t) {
    IconData icon;
    switch (a.type) {
      case 'image':
        icon = Icons.image;
        break;
      case 'video':
        icon = Icons.videocam;
        break;
      case 'audio':
        icon = Icons.mic;
        break;
      default:
        icon = Icons.brush;
    }
    return ActionChip(
      avatar: Icon(icon, size: 16, color: t.primary),
      label: Text(
        a.type == 'drawing' ? 'رسم' : a.type == 'audio' ? 'صوت' : a.type == 'video' ? 'فيديو' : 'صورة',
        style: TextStyle(color: t.textPrimary, fontSize: 12),
      ),
      backgroundColor: t.background,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(r12),
      ),
      onPressed: () => _viewAttachment(a),
    );
  }

  void _viewAttachment(Attachment a) {
    switch (a.type) {
      case 'image':
      case 'drawing':
        showDialog(
          context: context,
          builder: (_) => Dialog(
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(r12)),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(r12),
              child: InteractiveViewer(
                child: Image.file(File(a.path)),
              ),
            ),
          ),
        );
        break;
      case 'video':
        showDialog(
          context: context,
          builder: (_) => _VideoDialog(path: a.path),
        );
        break;
      case 'audio':
        _playAudio(a.path);
        break;
    }
  }

  final _audioPlayer = AudioPlayer();
  void _playAudio(String path) async {
    await _audioPlayer.stop();
    await _audioPlayer.play(DeviceFileSource(path));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('جاري تشغيل التسجيل الصوتي')),
      );
    }
  }

  @override
  void dispose() {
    _audioPlayer.dispose();
    super.dispose();
  }
}

// ==================== مشغل الفيديو ====================
class _VideoDialog extends StatefulWidget {
  final String path;
  const _VideoDialog({required this.path});
  @override
  State<_VideoDialog> createState() => _VideoDialogState();
}

class _VideoDialogState extends State<_VideoDialog> {
  late final VideoPlayerController _controller;

  @override
  void initState() {
    super.initState();
    _controller = VideoPlayerController.file(File(widget.path))
      ..initialize().then((_) {
        setState(() {});
        _controller.play();
      });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(r12)),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(r12),
        child: AspectRatio(
          aspectRatio: _controller.value.isInitialized
              ? _controller.value.aspectRatio
              : 16 / 9,
          child: _controller.value.isInitialized
              ? VideoPlayer(_controller)
              : const Center(child: CircularProgressIndicator()),
        ),
      ),
    );
  }
}

// ==================== نافذة إضافة موعد ====================
class AddEntryDialog extends StatefulWidget {
  final DateTime date;
  final Future<void> Function(Entry) onSave;
  const AddEntryDialog({super.key, required this.date, required this.onSave});

  static Future<void> show(BuildContext context, DateTime date,
      Future<void> Function(Entry) onSave) {
    return showDialog(
      context: context,
      builder: (_) => AddEntryDialog(date: date, onSave: onSave),
    );
  }

  @override
  State<AddEntryDialog> createState() => _AddEntryDialogState();
}

class _AddEntryDialogState extends State<AddEntryDialog> {
  String _kind = 'موعد';
  final _titleCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  TimeOfDay _time = TimeOfDay.now();
  final List<Attachment> _attachments = [];
  final _picker = ImagePicker();
  bool _recording = false;
  final _recorder = AudioRecorder();

  static String _dateStr(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Future<String> _newFilePath(String ext) async {
    final dir = await getApplicationDocumentsDirectory();
    final name = '${DateTime.now().millisecondsSinceEpoch}.$ext';
    return '${dir.path}/$name';
  }

  Future<void> _pickImage() async {
    final x = await _picker.pickImage(source: ImageSource.gallery);
    if (x != null) {
      setState(() => _attachments.add(Attachment(type: 'image', path: x.path)));
    }
  }

  Future<void> _pickVideo() async {
    final x = await _picker.pickVideo(source: ImageSource.gallery);
    if (x != null) {
      setState(() => _attachments.add(Attachment(type: 'video', path: x.path)));
    }
  }

  Future<void> _toggleRecording() async {
    if (_recording) {
      final path = await _recorder.stop();
      setState(() {
        _recording = false;
        if (path != null) {
          _attachments.add(Attachment(type: 'audio', path: path));
        }
      });
    } else {
      if (await _recorder.hasPermission()) {
        final path = await _newFilePath('m4a');
        await _recorder.start(const RecordConfig(), path: path);
        setState(() => _recording = true);
      }
    }
  }

  Future<void> _draw() async {
    final result = await showDialog<Uint8List>(
      context: context,
      builder: (_) => const _DrawingDialog(),
    );
    if (result != null) {
      final path = await _newFilePath('png');
      await File(path).writeAsBytes(result);
      setState(() => _attachments.add(Attachment(type: 'drawing', path: path)));
    }
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _noteCtrl.dispose();
    _recorder.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return AlertDialog(
      title: const Text('موعد جديد'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // نوع الموعد
            Wrap(
              spacing: 8,
              children: ['مهمة', 'هدف', 'موعد'].map((k) {
                final selected = _kind == k;
                final color = k == 'هدف'
                    ? Colors.teal
                    : k == 'موعد'
                        ? theme.colorScheme.primary
                        : Colors.orange;
                return ChoiceChip(
                  label: Text(k),
                  selected: selected,
                  selectedColor: color.withOpacity(0.25),
                  labelStyle: TextStyle(
                    color: selected ? color : theme.colorScheme.onSurface,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(r12),
                  ),
                  onSelected: (_) => setState(() => _kind = k),
                );
              }).toList(),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _titleCtrl,
              decoration: const InputDecoration(labelText: 'العنوان'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _noteCtrl,
              decoration: const InputDecoration(labelText: 'ملاحظات'),
              maxLines: 3,
              minLines: 1,
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              icon: const Icon(Icons.access_time),
              label: Text(
                  'الساعة: ${_time.hour.toString().padLeft(2, '0')}:${_time.minute.toString().padLeft(2, '0')}'),
              style: OutlinedButton.styleFrom(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(r12),
                ),
              ),
              onPressed: () async {
                final picked = await showTimePicker(
                    context: context, initialTime: _time);
                if (picked != null) setState(() => _time = picked);
              },
            ),
            const SizedBox(height: 12),
            // المرفقات
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                _attachBtn(Icons.image, 'صورة', _pickImage, theme),
                _attachBtn(Icons.videocam, 'فيديو', _pickVideo, theme),
                _attachBtn(
                  _recording ? Icons.stop : Icons.mic,
                  _recording ? 'إيقاف' : 'صوت',
                  _toggleRecording,
                  theme,
                  active: _recording,
                ),
                _attachBtn(Icons.brush, 'رسم', _draw, theme),
              ],
            ),
            if (_attachments.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                'المرفقات: ${_attachments.length}',
                style: TextStyle(color: theme.colorScheme.onSurface),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('إلغاء'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(r12),
            ),
          ),
          onPressed: () async {
            final title = _titleCtrl.text.trim();
            if (title.isEmpty) return;
            final entry = Entry(
              id: 0,
              date: _dateStr(widget.date),
              time:
                  '${_time.hour.toString().padLeft(2, '0')}:${_time.minute.toString().padLeft(2, '0')}',
              kind: _kind,
              title: title,
              note: _noteCtrl.text.trim(),
              attachments: _attachments,
            );
            await widget.onSave(entry);
            if (context.mounted) Navigator.pop(context);
          },
          child: const Text('حفظ'),
        ),
      ],
    );
  }

  Widget _attachBtn(IconData icon, String label, VoidCallback onTap,
      ThemeData theme,
      {bool active = false}) {
    return Column(
      children: [
        InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(r12),
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: active
                  ? Colors.red.withOpacity(0.2)
                  : theme.colorScheme.primary.withOpacity(0.1),
              borderRadius: BorderRadius.circular(r12),
            ),
            child: Icon(
              icon,
              color: active ? Colors.red : theme.colorScheme.primary,
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text(label, style: const TextStyle(fontSize: 11)),
      ],
    );
  }
}

// ==================== لوحة الرسم ====================
class _DrawingDialog extends StatefulWidget {
  const _DrawingDialog();
  @override
  State<_DrawingDialog> createState() => _DrawingDialogState();
}

class _DrawingDialogState extends State<_DrawingDialog> {
  final List<List<Offset>> _strokes = [];
  List<Offset> _current = [];

  static const _size = Size(320, 400);

  Future<Uint8List> _render() async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(
      recorder,
      Rect.fromLTWH(0, 0, _size.width, _size.height),
    );
    final bg = Paint()..color = Colors.white;
    canvas.drawRect(Rect.fromLTWH(0, 0, _size.width, _size.height), bg);
    final paint = Paint()
      ..color = Colors.black
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    for (final stroke in _strokes) {
      for (int i = 0; i < stroke.length - 1; i++) {
        canvas.drawLine(stroke[i], stroke[i + 1], paint);
      }
    }
    final img = await recorder
        .endRecording()
        .toImage(_size.width.toInt(), _size.height.toInt());
    final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
    return bytes!.buffer.asUint8List();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('ارسم هنا'),
      content: GestureDetector(
        onPanStart: (d) {
          _current = [d.localPosition];
          _strokes.add(_current);
        },
        onPanUpdate: (d) => setState(() => _current.add(d.localPosition)),
        child: Container(
          width: _size.width,
          height: _size.height,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(r12),
            border: Border.all(color: Colors.grey),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(r12),
            child: CustomPaint(
              painter: _SketchPainter(_strokes),
              size: _size,
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => setState(() => _strokes.clear()),
          child: const Text('مسح'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('إلغاء'),
        ),
        FilledButton(
          onPressed: () async {
            final bytes = await _render();
            if (context.mounted) Navigator.pop(context, bytes);
          },
          child: const Text('حفظ الرسم'),
        ),
      ],
    );
  }
}

class _SketchPainter extends CustomPainter {
  final List<List<Offset>> strokes;
  _SketchPainter(this.strokes);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.black
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    for (final stroke in strokes) {
      for (int i = 0; i < stroke.length - 1; i++) {
        canvas.drawLine(stroke[i], stroke[i + 1], paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _SketchPainter old) => true;
}

// ==================== تبويب المنبهات ====================
class TasksTab extends StatefulWidget {
  final List<Task> tasks;
  final AppTheme theme;
  final Future<bool> Function(String, DateTime, {bool silent}) onAdd;
  final Future<void> Function(Task) onMute;
  final Future<void> Function(Task) onDelete;
  const TasksTab({
    super.key,
    required this.tasks,
    required this.theme,
    required this.onAdd,
    required this.onMute,
    required this.onDelete,
  });
  @override
  State<TasksTab> createState() => _TasksTabState();
}

class _TasksTabState extends State<TasksTab> {
  static String _fmt(DateTime d) =>
      '${d.year}/${d.month}/${d.day}  ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

  Future<void> showAddDialog() async {
    final ctrl = TextEditingController();
    bool silent = false;
    DateTime picked = DateTime.now().add(const Duration(minutes: 5));
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: const Text('منبه جديد'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
              controller: ctrl,
              decoration: const InputDecoration(labelText: 'اسم المنبه'),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              icon: const Icon(Icons.access_time),
              label: Text('الوقت: ${_fmt(picked)}'),
              style: OutlinedButton.styleFrom(
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(r12)),
              ),
              onPressed: () async {
                final d = await showDatePicker(
                    context: ctx,
                    initialDate: picked,
                    firstDate: DateTime.now(),
                    lastDate: DateTime(2035));
                if (d == null) return;
                if (!ctx.mounted) return;
                final t = await showTimePicker(
                    context: ctx, initialTime: TimeOfDay.fromDateTime(picked));
                if (t == null) return;
                setD(() => picked =
                    DateTime(d.year, d.month, d.day, t.hour, t.minute));
              },
            ),
            SwitchListTile(
              title: const Text('منبه صامت'),
              subtitle: const Text('إشعار بدون صوت'),
              value: silent,
              onChanged: (v) => setD(() => silent = v),
            ),
          ]),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('إلغاء')),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('حفظ')),
          ],
        ),
      ),
    );
    final title = ctrl.text.trim();
    ctrl.dispose();
    if (ok != true || title.isEmpty) return;
    final added = await widget.onAdd(title, picked, silent: silent);
    if (!added && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('الوقت المختار قد مضى، اختر وقتاً في المستقبل')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final sorted = [...widget.tasks]..sort((a, b) => a.when.compareTo(b.when));
    final now = DateTime.now();
    final t = widget.theme;
    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton(
        onPressed: showAddDialog,
        tooltip: 'منبه جديد',
        child: const Icon(Icons.add),
      ),
      body: SafeArea(
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Text(
              'المنبهات',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.bold,
                color: t.textPrimary,
              ),
            ),
          ),
          Expanded(
            child: sorted.isEmpty
                ? Center(
                    child: Text(
                      'لا توجد منبهات بعد.\nاضغط + لإضافة منبه',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: t.textSecondary),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.only(bottom: 88),
                    itemCount: sorted.length,
                    itemBuilder: (_, i) {
                      final task = sorted[i];
                      final expired = task.when.isBefore(now);
                      return Card(
                        margin: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 3),
                        child: ListTile(
                          leading: Icon(
                            expired
                                ? Icons.check_circle_outline
                                : (task.muted ? Icons.alarm_off : Icons.alarm),
                            color: (task.muted || expired)
                                ? t.textSecondary
                                : t.primary,
                          ),
                          title: Text(
                            task.title,
                            style: TextStyle(
                              color: t.textPrimary,
                              decoration: task.muted
                                  ? TextDecoration.lineThrough
                                  : null,
                            ),
                          ),
                          subtitle: Text(
                            _fmt(task.when),
                            style: TextStyle(color: t.textSecondary),
                          ),
                          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                            if (!expired)
                              IconButton(
                                tooltip: task.muted ? 'تفعيل المنبه' : 'كتم المنبه',
                                icon: Icon(
                                  task.muted ? Icons.volume_off : Icons.volume_up,
                                  color: t.textSecondary,
                                ),
                                onPressed: () => widget.onMute(task),
                              ),
                            IconButton(
                              tooltip: 'حذف',
                              icon: Icon(Icons.delete, color: Colors.red[300]),
                              onPressed: () => widget.onDelete(task),
                            ),
                          ]),
                        ),
                      );
                    },
                  ),
          ),
        ]),
      ),
    );
  }
}

// ==================== تبويب المذكرات ====================
class DiaryTab extends StatefulWidget {
  final List<Note> notes;
  final AppTheme theme;
  final Future<void> Function(String, String, String) onAdd;
  final Future<void> Function(Note) onUpdate;
  final Future<void> Function(Note) onDelete;
  const DiaryTab({
    super.key,
    required this.notes,
    required this.theme,
    required this.onAdd,
    required this.onUpdate,
    required this.onDelete,
  });
  @override
  State<DiaryTab> createState() => _DiaryTabState();
}

class _DiaryTabState extends State<DiaryTab> {
  static const _moods = ['', '😊', '😢', '😍', '😤', '😴'];

  Future<void> _showNoteDialog({Note? existing}) async {
    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    final contentCtrl = TextEditingController(text: existing?.content ?? '');
    String mood = existing?.mood ?? '';
    final isNew = existing == null;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text(isNew ? 'مذكرة جديدة' : 'تعديل المذكرة'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(labelText: 'العنوان'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: contentCtrl,
                  decoration: const InputDecoration(
                      labelText: 'اكتب مذكراتك هنا...'),
                  maxLines: 6,
                  minLines: 3,
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: _moods.map((m) {
                    final selected = mood == m;
                    return GestureDetector(
                      onTap: () => setD(() => mood = m),
                      child: Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: selected
                              ? Theme.of(ctx).colorScheme.primary.withOpacity(0.2)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(r12),
                          border: selected
                              ? Border.all(
                                  color: Theme.of(ctx).colorScheme.primary)
                              : null,
                        ),
                        child: Text(
  m.isEmpty ? '—' : m,
  style: const TextStyle(
    fontSize: 20,
  ),
),
                      ),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('حفظ'),
            ),
          ],
        ),
      ),
    );

    if (ok != true) return;
    final title = titleCtrl.text.trim();
    final content = contentCtrl.text.trim();
    if (title.isEmpty && content.isEmpty) return;

    if (isNew) {
      await widget.onAdd(title, content, mood);
    } else {
      existing!.title = title;
      existing.content = content;
      existing.mood = mood;
      await widget.onUpdate(existing);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.theme;
    final sorted = [...widget.notes]
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton(
        onPressed: () => _showNoteDialog(),
        tooltip: 'مذكرة جديدة',
        child: const Icon(Icons.add),
      ),
      body: SafeArea(
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Text(
              'المذكرات',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.bold,
                color: t.textPrimary,
              ),
            ),
          ),
          Expanded(
            child: sorted.isEmpty
                ? Center(
                    child: Text(
                      'لا توجد مذكرات بعد.\nاضغط + لكتابة مذكرة',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: t.textSecondary),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.only(bottom: 88),
                    itemCount: sorted.length,
                    itemBuilder: (_, i) {
                      final n = sorted[i];
                      return Card(
                        margin: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 3),
                        child: ListTile(
                          leading: n.mood.isEmpty
                              ? Icon(Icons.menu_book, color: t.primary)
                              : Text(n.mood, style: const TextStyle(fontSize: 24)),
                          title: Text(
                            n.title.isEmpty ? 'بدون عنوان' : n.title,
                            style: TextStyle(
                              color: t.textPrimary,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          subtitle: Text(
                            '${n.content}\n${n.createdAt.year}/${n.createdAt.month}/${n.createdAt.day}',
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: t.textSecondary),
                          ),
                          isThreeLine: true,
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                icon: Icon(Icons.edit,
                                    color: t.textSecondary, size: 20),
                                onPressed: () => _showNoteDialog(existing: n),
                              ),
                              IconButton(
                                icon: Icon(Icons.delete,
                                    color: Colors.red[300], size: 20),
                                onPressed: () => widget.onDelete(n),
                              ),
                            ],
                          ),
                          onTap: () => _showNoteDialog(existing: n),
                        ),
                      );
                    },
                  ),
          ),
        ]),
      ),
    );
  }
}

// ==================== فيونا — المساعد الذكي ====================
class _ChatMessage {
  final String text;
  final bool isUser;
  _ChatMessage(this.text, this.isUser);
}

class FionaTab extends StatefulWidget {
  final List<Entry> entries;
  final List<Task> tasks;
  final int preReminderDays;
  final AppTheme theme;
  const FionaTab({
    super.key,
    required this.entries,
    required this.tasks,
    required this.preReminderDays,
    required this.theme,
  });
  @override
  State<FionaTab> createState() => _FionaTabState();
}

class _FionaTabState extends State<FionaTab> {
  final _ctrl = TextEditingController();
  final List<_ChatMessage> _messages = [];
  final _scroll = ScrollController();

  static const _quotes = [
    'النجاح ليس نهائياً والفشل ليس قاتلاً، الشجاعة للاستمرار هي ما يهم.',
    'من يريد شيئاً يبحث له بوسيلة، ومن لا يريد شيئاً يبحث له بعذر.',
    'لا تنتظر الفرصة المثالية، اصنعها بنفسك.',
    'العلم يبني بيوتاً لا عماد لها، والجهل يهدم بيت العز والكرم.',
    'خطوة صغيرة كل يوم خير من خطة كبيرة لا تُنفذ.',
    'أنت أقوى مما تظن، وأقرب لهدفك مما تتخيل.',
    'الاستمرارية تغلب الحماس دائماً.',
    'من جدّ وجد، ومن زرع حصد.',
    'لا تُقارن نفسك بالآخرين، قارن نفسك بمن كنته بالأمس.',
    'العقبات هي تلك الأشياء المخيفة التي تراها عندما تبعد عينيك عن هدفك.',
    'كل خبير كان مرةً مبتدئاً لم يستسلم.',
    'اعمل بصمت ودع نجاحك يصنع الضجيج.',
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _greet());
  }

  static String _dayKey(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  void _greet() {
    final h = DateTime.now().hour;
    final greeting = h < 12
        ? 'صباح الخير يا بطل'
        : h < 18
            ? 'مساء النور'
            : 'مساء الخير';
    final today = widget.entries.where((e) => e.date == _dayKey(DateTime.now()));
    final upcoming = _upcomingAppointments();
    final buffer = StringBuffer()
      ..writeln('$greeting! أنا فيونا، سكرتيرتك الشخصية.')
      ..writeln('لديك اليوم ${today.length} موعد/مهمة/هدف.');
      if (upcoming.isNotEmpty) {
        buffer.writeln('تذكير مهم: لديك ${upcoming.length} موعد قادم خلال ${widget.preReminderDays} أيام:');
        for (final e in upcoming.take(3)) {
          buffer.writeln('• ${e.title} — ${e.date} ${e.time}');
        }
      } else {
        buffer.writeln('لا توجد مواعيد قريبة. يومك بانتظارك!');
      }
      buffer.write('كيف أقدر أساعدك؟');
    _addFiona(buffer.toString());
  }

  List<Entry> _upcomingAppointments() {
    final now = DateTime.now();
    final limit = now.add(Duration(days: widget.preReminderDays));
    return widget.entries
        .where((e) =>
            e.kind == 'موعد' &&
            !e.done &&
            e.dateTime.isAfter(now) &&
            !e.dateTime.isAfter(limit))
        .toList()
      ..sort((a, b) => a.dateTime.compareTo(b.dateTime));
  }

  void _addFiona(String text) {
    setState(() => _messages.add(_ChatMessage(text, false)));
    _scrollToEnd();
  }

  void _send(String text) {
    final input = text.trim();
    if (input.isEmpty) return;
    setState(() => _messages.add(_ChatMessage(input, true)));
    _ctrl.clear();
    _scrollToEnd();
    Future.delayed(const Duration(milliseconds: 600), () {
      _addFiona(_reply(input));
    });
  }

  String _reply(String input) {
    final now = DateTime.now();
    final todayKey = _dayKey(now);

    if (input.contains('حفز') || input.contains('تحفيز') || input.contains('دافع')) {
      final q = _quotes[now.millisecond % _quotes.length];
      return 'إليك ما أحمله لك اليوم:\n"$q"\nأنت قادر، واصل!';
    }

    if (input.contains('موعد') || input.contains('قادم') || input.contains('تذكير')) {
      final upcoming = _upcomingAppointments();
      if (upcoming.isEmpty) {
        return 'لا توجد مواعيد خلال ${widget.preReminderDays} الأيام القادمة. استغل الوقت في أهدافك!';
      }
      final buffer = StringBuffer('مواعيدك القادمة:\n');
      for (final e in upcoming) {
        buffer.writeln('• ${e.title} — ${e.date} الساعة ${e.time}');
      }
      return buffer.toString();
    }

    if (input.contains('لخص') || input.contains('ملخص') || input.contains('يومي')) {
      final today = widget.entries.where((e) => e.date == todayKey).toList()
        ..sort((a, b) => a.time.compareTo(b.time));
      if (today.isEmpty) return 'يومك خالٍ من المواعيد. يوم مثالي للراحة أو لتحقيق هدف جديد!';
      final buffer = StringBuffer('جدول اليوم:\n');
      for (final e in today) {
        buffer.writeln('${e.done ? '✓' : '○'} ${e.time} — ${e.kind}: ${e.title}');
      }
      return buffer.toString();
    }

    if (input.contains('إحصاء') || input.contains('إنجاز') || input.contains('إحصائيات') || input.contains('تقدم')) {
      final total = widget.entries.length;
      final done = widget.entries.where((e) => e.done).length;
      final pct = total == 0 ? 0 : ((done / total) * 100).round();
      final goals = widget.entries.where((e) => e.kind == 'هدف' && !e.done).length;
      return 'إحصائياتك:\n'
          'إجمالي المواعيد: $total\n'
          'المُنجزة: $done\n'
          'نسبة الإنجاز: $pct%\n'
          'أهداف قيد التحقيق: $goals\n'
          '${pct >= 70 ? 'ممتاز! استمر بهذا المستوى.' : pct >= 40 ? 'جيد، لكن بإمكانك المزيد!' : 'ابدأ بخطوة صغيرة اليوم، كل شيء يبدأ ببداية.'}';
    }

    if (input.contains('هدف')) {
      final goals = widget.entries.where((e) => e.kind == 'هدف' && !e.done).toList();
      if (goals.isEmpty) return 'لا توجد أهداف حالياً. أضف هدفاً جديداً من تبويب التقويم وابدأ رحلتك!';
      final buffer = StringBuffer('أهدافك قيد التحقيق (${goals.length}):\n');
      for (final g in goals.take(5)) {
        buffer.writeln('• ${g.title} — ${g.date}');
      }
      buffer.write('تذكر: الهدف الواحد المُنجز خير من عشرة مؤجلة!');
      return buffer.toString();
    }

    if (input.contains('شكرا') || input.contains('شكراً') || input.contains('ممتاز')) {
      return 'العفو! أنا هنا دائماً لخدمتك. بالتوفيق!';
    }

    if (input.contains('مرحبا') || input.contains('مرحباً') || input.contains('السلام')) {
      return 'أهلاً بك! أنا فيونا. جرّب أن تسألني: حفزني، مواعيدي القادمة، لخص يومي، إحصائياتي، أو أهدافي.';
    }

    return 'يمكنني مساعدتك في:\n'
        '• "حفزني" — اقتباس تحفيزي\n'
        '• "مواعيدي القادمة" — مواعيد الأيام القادمة\n'
        '• "لخص يومي" — جدول اليوم\n'
        '• "إحصائياتي" — نسب إنجازك\n'
        '• "أهدافي" — أهدافك الحالية';
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(_scroll.position.maxScrollExtent,
            duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
      }
    });
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.theme;
    return SafeArea(
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Row(children: [
            CircleAvatar(
              backgroundColor: t.primary.withOpacity(0.2),
              child: Icon(Icons.auto_awesome, color: t.primary),
            ),
            const SizedBox(width: 10),
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('فيونا',
                  style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: t.textPrimary)),
              Text('سكرتيرتك الشخصية',
                  style: TextStyle(fontSize: 12, color: t.textSecondary)),
            ]),
          ]),
        ),
        // اختصارات سريعة
        SizedBox(
          height: 40,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            children: ['حفزني', 'مواعيدي القادمة', 'لخص يومي', 'إحصائياتي', 'أهدافي']
                .map((q) => Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ActionChip(
                        label: Text(q, style: TextStyle(color: t.primary)),
                        backgroundColor: t.primary.withOpacity(0.1),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(r12)),
                        onPressed: () => _send(q),
                      ),
                    ))
                .toList(),
          ),
        ),
        const SizedBox(height: 8),
        // الرسائل
        Expanded(
          child: ListView.builder(
            controller: _scroll,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            itemCount: _messages.length,
            itemBuilder: (_, i) {
              final m = _messages[i];
              return Align(
                alignment: m.isUser ? Alignment.centerLeft : Alignment.centerRight,
                child: Container(
                  margin: const EdgeInsets.symmetric(vertical: 4),
                  padding: const EdgeInsets.symmetric(
                      horizontal: 14, vertical: 10),
                  constraints: BoxConstraints(
                    maxWidth: MediaQuery.of(context).size.width * 0.75,
                  ),
                  decoration: BoxDecoration(
                    color: m.isUser
                        ? t.primary
                        : t.surface,
                    borderRadius: BorderRadius.circular(r12),
                    border: m.isUser
                        ? null
                        : Border.all(color: t.primary.withOpacity(0.3)),
                  ),
                  child: Text(
                    m.text,
                    style: TextStyle(
                      color: m.isUser
                          ? (t.mode == ThemeMode.dark ? Colors.black : Colors.white)
                          : t.textPrimary,
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        // حقل الإدخال
        Padding(
          padding: const EdgeInsets.all(8),
          child: Row(children: [
            Expanded(
              child: TextField(
                controller: _ctrl,
                decoration: const InputDecoration(
                  hintText: 'اكتب رسالتك لفيونا...',
                ),
                onSubmitted: _send,
              ),
            ),
            const SizedBox(width: 8),
            FloatingActionButton.small(
              onPressed: () => _send(_ctrl.text),
              child: const Icon(Icons.send),
            ),
          ]),
        ),
      ]),
    );
  }
}

// ==================== تبويب الإعدادات ====================
class SettingsTab extends StatelessWidget {
  final AppTheme theme;
  final Future<void> Function(String) onThemeChange;
  final Future<void> Function() onMuteAll;
  final int preReminderDays;
  final Future<void> Function(int) onPreReminderChange;
  final Future<String> Function() onExport;
  final Future<void> Function() onImport;
  const SettingsTab({
    super.key,
    required this.theme,
    required this.onThemeChange,
    required this.onMuteAll,
    required this.preReminderDays,
    required this.onPreReminderChange,
    required this.onExport,
    required this.onImport,
  });

  @override
  Widget build(BuildContext context) {
    final t = theme;
    return SafeArea(
      child: ListView(children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Text(
            'الإعدادات',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.bold,
              color: t.textPrimary,
            ),
          ),
        ),

        // سمات التطبيق
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Text('سمة التطبيق',
              style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: t.textPrimary)),
        ),
        ...AppThemes.all.map((th) => RadioListTile<String>(
              title: Text(th.name, style: TextStyle(color: t.textPrimary)),
              subtitle: Row(children: [
                _colorDot(th.primary),
                const SizedBox(width: 4),
                _colorDot(th.secondary),
                const SizedBox(width: 4),
                _colorDot(th.accent),
              ]),
              value: th.name,
              groupValue: t.name,
              activeColor: t.primary,
              onChanged: (v) {
                if (v != null) onThemeChange(v);
              },
            )),

        const Divider(),

        // التذكير المسبق
        ListTile(
          leading: Icon(Icons.notifications_active, color: t.primary),
          title: Text('التذكير المسبق بالمواعيد',
              style: TextStyle(color: t.textPrimary)),
          subtitle: Text('يذكرك فيونا قبل الموعد بـ $preReminderDays يوم',
              style: TextStyle(color: t.textSecondary)),
          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
            IconButton(
              icon: Icon(Icons.remove_circle_outline, color: t.primary),
              onPressed: preReminderDays > 0
                  ? () => onPreReminderChange(preReminderDays - 1)
                  : null,
            ),
            Text('$preReminderDays',
                style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: t.textPrimary)),
            IconButton(
              icon: Icon(Icons.add_circle_outline, color: t.primary),
              onPressed: preReminderDays < 14
                  ? () => onPreReminderChange(preReminderDays + 1)
                  : null,
            ),
          ]),
        ),

        const Divider(),

        ListTile(
          leading: Icon(Icons.notifications, color: t.primary),
          title: Text('اختبار المنبه', style: TextStyle(color: t.textPrimary)),
          subtitle: Text('تجربة صوت التنبيه الآن',
              style: TextStyle(color: t.textSecondary)),
          onTap: () => notif.show(
            999,
            'PHENIXA Notes',
            'التنبيهات تعمل بنجاح!',
            NotificationDetails(
              android: AndroidNotificationDetails(
                'alarm',
                'تنبيهات صوتية',
                importance: Importance.max,
                priority: Priority.high,
                color: t.primary,
              ),
              iOS: const DarwinNotificationDetails(
                  presentAlert: true, presentSound: true, presentBadge: true),
            ),
          ),
        ),
        ListTile(
          leading: Icon(Icons.volume_off, color: t.textSecondary),
          title: Text('كتم جميع المنبهات',
              style: TextStyle(color: t.textPrimary)),
          subtitle: Text('إلغاء جميع التنبيهات المجدولة',
              style: TextStyle(color: t.textSecondary)),
          onTap: () async {
            await onMuteAll();
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('تم كتم جميع المنبهات')),
              );
            }
          },
        ),

        const Divider(),

        // النسخ الاحتياطي و iCloud
        ListTile(
          leading: Icon(Icons.cloud_upload, color: t.primary),
          title: Text('تصدير نسخة احتياطية',
              style: TextStyle(color: t.textPrimary)),
          subtitle: Text('حفظ جميع بياناتك في ملف',
              style: TextStyle(color: t.textSecondary)),
          onTap: () async {
            final path = await onExport();
            if (context.mounted) {
              showDialog(
                context: context,
                builder: (_) => AlertDialog(
                  title: const Text('تم التصدير'),
                  content: Text('حُفظت النسخة في:\n$path'),
                  actions: [
                    FilledButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('حسناً'),
                    ),
                  ],
                ),
              );
            }
          },
        ),
        ListTile(
          leading: Icon(Icons.cloud_download, color: t.primary),
          title: Text('استيراد نسخة احتياطية',
              style: TextStyle(color: t.textPrimary)),
          subtitle: Text('استرجاع بياناتك من ملف',
              style: TextStyle(color: t.textSecondary)),
          onTap: () async {
            await onImport();
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('تم استيراد البيانات')),
              );
            }
          },
        ),
        ListTile(
          leading: Icon(Icons.cloud, color: t.textSecondary),
          title: Text('المزامنة مع iCloud',
              style: TextStyle(color: t.textPrimary)),
          subtitle: Text('تتطلب حساب مطوّر Apple — ستتوفر في التحديث القادم',
              style: TextStyle(color: t.textSecondary)),
          onTap: () {},
        ),

        const Divider(),

        Padding(
          padding: const EdgeInsets.all(16),
          child: Text(
            'PHENIXA Notes\nدفتر مواعيدك الذكي مع مساعدتك فيونا.\nاصنع، خطط، وحقق.',
            style: TextStyle(color: t.textSecondary),
          ),
        ),
      ]),
    );
  }

  Widget _colorDot(Color c) => Container(
        width: 16,
        height: 16,
        decoration: BoxDecoration(
          color: c,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white24),
        ),
      );
}

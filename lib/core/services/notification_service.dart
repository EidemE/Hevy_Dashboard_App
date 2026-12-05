import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb, defaultTargetPlatform, TargetPlatform;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tz;
import 'package:android_alarm_manager_plus/android_alarm_manager_plus.dart';

// Clés partagées avec le callback d'alarme (isolat séparé : il ne voit que le stockage)
const String _lastImportDateKey = 'last_import_date';
const String _reminderTitleKey = 'reminder_title';
const String _reminderBodyKey = 'reminder_body';
const String _channelNameKey = 'reminder_channel_name';
const String _channelDescriptionKey = 'reminder_channel_description';
const String _lastReminderKey = 'last_import_reminder_for';
const String _channelId = 'import_reminder';
const int _importReminderId = 1001;
const Duration _importReminderDelay = Duration(days: 3);

/// Notification de rappel, textes traduits enregistrés par l'app.
/// Sans textes enregistrés (aucun rappel programmé), rien n'est affiché.
NotificationDetails? _detailsFromPrefs(SharedPreferences prefs) {
  final String? channelName = prefs.getString(_channelNameKey);
  if (channelName == null) return null;
  return NotificationDetails(
    android: AndroidNotificationDetails(
      _channelId,
      channelName,
      channelDescription: prefs.getString(_channelDescriptionKey),
      importance: Importance.defaultImportance,
      priority: Priority.defaultPriority,
    ),
  );
}

/// Affiche le rappel une seule fois par import, que le déclencheur soit le
/// minuteur de l'app ou l'alarme (isolat séparé).
Future<void> _showReminderOnce(FlutterLocalNotificationsPlugin plugin) async {
  final prefs = await SharedPreferences.getInstance();
  // Le cache peut être périmé : l'autre isolat a pu marquer le rappel comme fait
  await prefs.reload();

  final String? lastImport = prefs.getString(_lastImportDateKey);
  final String? title = prefs.getString(_reminderTitleKey);
  final String? body = prefs.getString(_reminderBodyKey);
  final NotificationDetails? details = _detailsFromPrefs(prefs);
  if (lastImport == null || title == null || body == null || details == null) return;
  if (DateTime.now().difference(DateTime.parse(lastImport)) < _importReminderDelay) return;
  if (prefs.getString(_lastReminderKey) == lastImport) return; // déjà rappelé

  // Marqué avant l'affichage : un second déclencheur concurrent s'arrête au contrôle
  await prefs.setString(_lastReminderKey, lastImport);
  await plugin.show(
    id: _importReminderId,
    title: title,
    body: body,
    notificationDetails: details,
  );
}

// Callback for Android Alarm Manager - must be top-level function
@pragma('vm:entry-point')
void importReminderAlarmCallback() async {
  try {
    WidgetsFlutterBinding.ensureInitialized();
    DartPluginRegistrant.ensureInitialized();

    final plugin = FlutterLocalNotificationsPlugin();
    const androidInit = AndroidInitializationSettings('@drawable/ic_notification');
    await plugin.initialize(settings: const InitializationSettings(android: androidInit));
    await _showReminderOnce(plugin);
  } catch (e) {
    // Silent failure - alarm manager callback
  }
}

class NotificationService {
  NotificationService._();

  static final NotificationService instance = NotificationService._();

  static const int _alarmId = 1001;

  final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  // Initialisation unique, même appelée en parallèle (démarrage + premier rappel)
  Future<void>? _initFuture;
  Timer? _androidTimer;

  bool get _isAndroid => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<void> init() {
    if (kIsWeb) return Future<void>.value();
    return _initFuture ??= _init().catchError((Object e) {
      debugPrint('Erreur d\'initialisation des notifications: $e');
      _initFuture = null; // nouvel essai au prochain appel
    });
  }

  Future<void> _init() async {
    if (_isAndroid) {
      await AndroidAlarmManager.initialize();
    }

    tz.initializeTimeZones();

    const androidInit = AndroidInitializationSettings('@drawable/ic_notification');
    await _plugin.initialize(settings: const InitializationSettings(android: androidInit));

    if (_isAndroid) {
      try {
        final androidPlugin =
            _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
        await androidPlugin?.requestNotificationsPermission();
      } catch (e) {
        // Permission request failed - continue anyway
      }
    }
  }

  Future<void> scheduleImportReminder({
    required DateTime lastImportDate,
    required String title,
    required String body,
    required String channelName,
    required String channelDescription,
  }) async {
    if (!_isAndroid) return;

    try {
      await init();
      await _plugin.cancel(id: _importReminderId);

      // Enregistré pour le callback d'alarme (isolat séparé)
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_lastImportDateKey, lastImportDate.toIso8601String());
      await prefs.setString(_reminderTitleKey, title);
      await prefs.setString(_reminderBodyKey, body);
      await prefs.setString(_channelNameKey, channelName);
      await prefs.setString(_channelDescriptionKey, channelDescription);

      final scheduledAt = lastImportDate.add(_importReminderDelay);
      if (!scheduledAt.isAfter(DateTime.now())) {
        // Échéance dépassée (app rouverte après le délai, alarme perdue...) :
        // rappeler maintenant, une seule fois par import.
        await _showReminderOnce(_plugin);
        return;
      }

      // Minuteur tant que l'app est ouverte
      _androidTimer?.cancel();
      _androidTimer = Timer(scheduledAt.difference(DateTime.now()), () {
        _showReminderOnce(_plugin);
      });

      // Alarme système pour l'app fermée
      await _scheduleAlarm(scheduledAt);
    } catch (e) {
      debugPrint('Erreur lors de la programmation du rappel: $e');
    }
  }

  Future<void> _scheduleAlarm(DateTime scheduledAt) async {
    try {
      await AndroidAlarmManager.oneShotAt(
        scheduledAt,
        _alarmId,
        importReminderAlarmCallback,
        exact: true,
        wakeup: true,
        // Permission RECEIVE_BOOT_COMPLETED déclarée : l'alarme survit au redémarrage
        rescheduleOnReboot: true,
      );
    } catch (e) {
      // Alarme exacte refusée par le système : un rappel approximatif suffit
      debugPrint('Alarme exacte refusée, repli sur une alarme non exacte: $e');
      await AndroidAlarmManager.oneShotAt(
        scheduledAt,
        _alarmId,
        importReminderAlarmCallback,
        exact: false,
        wakeup: true,
        rescheduleOnReboot: true,
      );
    }
  }

  Future<void> cancelImportReminder() async {
    if (!_isAndroid) return;

    try {
      await init();
      _androidTimer?.cancel();
      _androidTimer = null;
      await AndroidAlarmManager.cancel(_alarmId);
      await _plugin.cancel(id: _importReminderId);

      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_lastReminderKey);
    } catch (e) {
      debugPrint('Erreur lors de l\'annulation du rappel: $e');
    }
  }
}

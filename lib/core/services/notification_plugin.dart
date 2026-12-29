import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// The one place that initialises flutter_local_notifications.
///
/// The plugin is a process-wide singleton and `initialize()` replaces the tap
/// callback, so FCMService and LocalNotificationScheduler each initialising it
/// meant the later one silently disabled the other's tap handling. Both now
/// register a listener here and the single callback fans out to all of them.
class NotificationPlugin {
  NotificationPlugin._();

  static final FlutterLocalNotificationsPlugin instance = FlutterLocalNotificationsPlugin();
  static final List<void Function(NotificationResponse)> _tapListeners = [];
  static Future<void>? _init;

  static const AndroidNotificationChannel channelV1 = AndroidNotificationChannel(
    'ewumate_high_priority_reminders_v1',
    'Task Reminders',
    description: 'Notifications for class and task timing',
    importance: Importance.max,
    playSound: true,
    enableVibration: true,
  );
  static const AndroidNotificationChannel channelV2 = AndroidNotificationChannel(
    'ewumate_high_priority_reminders_v2',
    'Task Reminders (V2)',
    description: 'Notifications for class and task timing',
    importance: Importance.max,
    playSound: true,
    enableVibration: true,
  );

  /// Adds a tap listener (idempotent per function instance).
  static void addTapListener(void Function(NotificationResponse) listener) {
    if (!_tapListeners.contains(listener)) _tapListeners.add(listener);
  }

  static Future<void> ensureInitialized() => _init ??= _doInit();

  static Future<void> _doInit() async {
    try {
      await instance.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@drawable/ic_notification'),
          iOS: DarwinInitializationSettings(),
        ),
        onDidReceiveNotificationResponse: (response) {
          for (final l in List.of(_tapListeners)) {
            try {
              l(response);
            } catch (e) {
              if (kDebugMode) debugPrint('[NotificationPlugin] tap listener error: $e');
            }
          }
        },
      );
      final android = instance.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      await android?.createNotificationChannel(channelV1);
      await android?.createNotificationChannel(channelV2);
    } catch (e) {
      _init = null; // allow a retry
      if (kDebugMode) debugPrint('[NotificationPlugin] init error: $e');
    }
  }

  /// Whether the user lets this app post notifications (Android 13+ can say no).
  static Future<bool> areNotificationsEnabled() async {
    try {
      final android = instance.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      if (android != null) return await android.areNotificationsEnabled() ?? false;
      final ios = instance.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();
      if (ios != null) {
        final p = await ios.checkPermissions();
        return p?.isEnabled ?? false;
      }
    } catch (_) {}
    return false;
  }

  /// This install's FCM token, the key of its sync.device_tokens row.
  static Future<String?> fcmToken() async {
    if (kIsWeb || Firebase.apps.isEmpty) return null;
    try {
      // ignore: deprecated_member_use
      return await FirebaseMessaging.instance.getToken();
    } catch (_) {
      return null;
    }
  }
}

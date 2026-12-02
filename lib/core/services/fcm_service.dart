import 'dart:convert';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:go_router/go_router.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import '../../firebase_options.dart';
import '../router/app_router.dart';
import '../widgets/glass_kit.dart';
import '../repositories/notification_repository.dart';
import '../models/notification.dart' as model;
import '../data/sync/sync_signals.dart';

class PendingNotificationAction {
  final String title;
  final String body;
  final String? url;
  final String? imageUrl;

  PendingNotificationAction({
    required this.title,
    required this.body,
    this.url,
    this.imageUrl,
  });
}

final fcmServiceProvider = Provider<FCMService>((ref) => FCMService(ref));

class FCMService {
  final Ref _ref;
  FirebaseMessaging? _messagingInstance;
  FirebaseMessaging get _messaging => _messagingInstance ??= FirebaseMessaging.instance;
  SupabaseClient get _supabase => Supabase.instance.client;
  final FlutterLocalNotificationsPlugin _localNotifications = FlutterLocalNotificationsPlugin();

  bool isDashboardStable = false;
  PendingNotificationAction? _pendingAction;
  PendingNotificationAction? get pendingAction => _pendingAction;

  void clearPendingAction() {
    _pendingAction = null;
  }

  FCMService(this._ref);

  Future<void> initialize() async {
    try {
      if (Firebase.apps.isEmpty) {
        debugPrint('[FCM] Firebase not initialized. Skipping FCM setup.');
        return;
      }
    } catch (e) {
      debugPrint('[FCM] Firebase check notice: $e');
      return;
    }
    // 0. On Web, check URL parameters from firebase-messaging-sw.js click
    if (kIsWeb) {
      try {
        final uri = Uri.base;
        final notifTitle = uri.queryParameters['notif_title'];
        if (notifTitle != null && notifTitle.isNotEmpty) {
          final notifBody = uri.queryParameters['notif_body'];
          final notifUrl = uri.queryParameters['notif_url'];
          final notifImage = uri.queryParameters['notif_image'];
          Future.delayed(const Duration(milliseconds: 2000), () {
            _handleIncomingAction(notifTitle, notifBody, notifUrl, notifImage);
          });
        }
      } catch (_) {}
    }

    // 1. Setup Local Notifications (mobile only)
    if (!kIsWeb) {
      const AndroidInitializationSettings initializationSettingsAndroid = AndroidInitializationSettings('@mipmap/ic_launcher');
      const DarwinInitializationSettings initializationSettingsDarwin = DarwinInitializationSettings(
        requestAlertPermission: true,
        requestBadgePermission: true,
        requestSoundPermission: true,
      );
      const InitializationSettings initializationSettings = InitializationSettings(
        android: initializationSettingsAndroid,
        iOS: initializationSettingsDarwin,
      );

      await _localNotifications.initialize(
        settings: initializationSettings,
        onDidReceiveNotificationResponse: (NotificationResponse response) async {
          final payload = response.payload;
          if (payload != null && payload.isNotEmpty) {
            try {
              final data = jsonDecode(payload);
              Future.delayed(const Duration(milliseconds: 200), () {
                _handleIncomingAction(data['title'], data['body'], data['url'], data['image']);
              });
            } catch (_) {}
          }
        },
      );

      const AndroidNotificationChannel channelV2 = AndroidNotificationChannel(
        'ewumate_high_priority_reminders_v2', 
        'High Priority Reminders',
        description: 'Notifications for class, task timing and announcements',
        importance: Importance.max,
        playSound: true,
        enableVibration: true,
      );

      const AndroidNotificationChannel channelV1 = AndroidNotificationChannel(
        'ewumate_high_priority_reminders_v1', 
        'Task Reminders',
        description: 'Notifications for class and task timing',
        importance: Importance.max,
        playSound: true,
        enableVibration: true,
      );

      final androidImplementation = _localNotifications.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      await androidImplementation?.createNotificationChannel(channelV2);
      await androidImplementation?.createNotificationChannel(channelV1);
      try {
        await androidImplementation?.requestNotificationsPermission();
      } catch (_) {}
    }

    // Terminated state message tap
    try {
      final initialMessage = await FirebaseMessaging.instance.getInitialMessage();
      if (initialMessage != null) {
        Future.delayed(const Duration(milliseconds: 2500), () {
          final img = initialMessage.notification?.android?.imageUrl ?? 
                      initialMessage.notification?.apple?.imageUrl ?? 
                      (initialMessage.data['image'] as String?) ??
                      (initialMessage.data['image_url'] as String?) ??
                      (initialMessage.data['imageUrl'] as String?);
          final url = (initialMessage.data['url'] as String?) ?? (initialMessage.data['link'] as String?);
          _handleIncomingAction(
            initialMessage.notification?.title ?? initialMessage.data['title'],
            initialMessage.notification?.body ?? initialMessage.data['body'],
            url,
            img,
          );
        });
      }
    } catch (_) {}

    if (!kIsWeb) {
      await _messaging.setForegroundNotificationPresentationOptions(
        alert: true,
        badge: true,
        sound: true,
      );
    }

    // Request permission (silently / provisionally if on web, or normal prompt)
    try {
      await _messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
        provisional: true,
      );
    } catch (_) {}

    // Foreground listener
    FirebaseMessaging.onMessage.listen((RemoteMessage message) {
      // Any push (silent sync notice or a visible notification) means server data changed: pull it.
      SyncSignals.instance.request(reason: 'fcm');
      if (message.data['type'] == 'sync' && message.notification == null) return;
      final notifTitle = message.notification?.title ?? 
                         (message.data['title'] as String?) ?? 
                         'New Notification';
      final notifBody = message.notification?.body ?? 
                        (message.data['body'] as String?) ?? 
                        '';
      final routingUrl = (message.data['url'] as String?) ?? 
                         (message.data['link'] as String?);
      final notifImage = message.notification?.android?.imageUrl ?? 
                         message.notification?.apple?.imageUrl ?? 
                         (message.data['image'] as String?) ??
                         (message.data['image_url'] as String?) ??
                         (message.data['imageUrl'] as String?);

      // Save locally
      try {
        final userId = _supabase.auth.currentUser?.id;
        if (userId != null) {
          final newNotif = model.Notification(
            id: message.messageId ?? DateTime.now().millisecondsSinceEpoch.toString(),
            userId: userId,
            title: notifTitle,
            body: notifBody,
            type: (message.data['type'] as String?) ?? 'system',
            isRead: false,
            createdAt: message.sentTime ?? DateTime.now(),
            payload: {
              ...message.data,
              if (routingUrl != null) 'url': routingUrl,
              if (notifImage != null) 'image': notifImage,
            },
          );
          _ref.read(notificationRepositoryProvider).saveLocalNotification(newNotif);
        }
      } catch (_) {}

      // On Web: show in-app popup dialog directly
      if (kIsWeb) {
        showNotificationPopup(notifTitle, notifBody, routingUrl, notifImage);
      } else {
        // On Mobile: show heads-up local notification
        final int notifId = (message.messageId?.hashCode ?? DateTime.now().millisecondsSinceEpoch).remainder(100000).abs();
        _localNotifications.show(
          id: notifId,
          title: notifTitle,
          body: notifBody,
          notificationDetails: NotificationDetails(
            android: const AndroidNotificationDetails(
              'ewumate_high_priority_reminders_v2',
              'High Priority Reminders',
              channelDescription: 'Notifications for class, task timing and announcements',
              icon: '@mipmap/ic_launcher',
              importance: Importance.max,
              priority: Priority.high,
            ),
            iOS: const DarwinNotificationDetails(presentAlert: true, presentSound: true),
          ),
          payload: jsonEncode({
            'title': notifTitle, 
            'body': notifBody, 
            'url': routingUrl, 
            'image': notifImage
          }),
        );
      }
    });

    FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
      Future.delayed(const Duration(milliseconds: 800), () {
        final img = message.notification?.android?.imageUrl ?? 
                    message.notification?.apple?.imageUrl ?? 
                    (message.data['image'] as String?) ??
                    (message.data['image_url'] as String?) ??
                    (message.data['imageUrl'] as String?);
        final url = (message.data['url'] as String?) ?? (message.data['link'] as String?);
        _handleIncomingAction(
          message.notification?.title ?? message.data['title'], 
          message.notification?.body ?? message.data['body'], 
          url,
          img,
        );
      });
    });

    // Listen to token refresh
    // ignore: deprecated_member_use
    _messaging.onTokenRefresh.listen((token) {
      _saveTokenToDatabase(token);
    });

    // Sync token on startup
    await syncToken();
  }

  /// Explicitly retrieve the device token and register it with the current user in Supabase
  Future<void> syncToken([int retryCount = 0]) async {
    try {
      if (Firebase.apps.isEmpty) return;
      final vapidKey = kIsWeb ? 'BO0Po4qenG7jOO_N-TIl1Ers3m46ehFoPthGQJ__Wxz9hjfuNtLNu6lqDsM_Cndjw6AADbo_x-E4K3Nu9mr_dI8' : null;
      // ignore: deprecated_member_use
      final token = await _messaging.getToken(vapidKey: vapidKey);
      if (token != null) {
        final saved = await _saveTokenToDatabase(token);
        if (!saved && retryCount < 3) {
          Future.delayed(Duration(seconds: (retryCount + 1) * 2), () {
            syncToken(retryCount + 1);
          });
        }
      }
    } catch (e) {
      debugPrint("[FCM] syncToken error: $e");
    }
  }

  Future<bool> _saveTokenToDatabase(String token) async {
    try {
      final user = _supabase.auth.currentUser;
      if (user != null) {
        final platform = kIsWeb ? 'web' : 'mobile';
        try {
          await _supabase.rpc('register_fcm_token', params: {
            'p_token': token,
            'p_platform': platform,
          });
        } catch (_) {
          await _supabase.from('fcm_tokens').upsert({
            'user_id': user.id,
            'token': token,
            'platform': platform,
            'updated_at': DateTime.now().toIso8601String(),
          }, onConflict: 'token');
        }
        debugPrint("[FCM] Token saved successfully for user ${user.id}");
        return true;
      } else {
        debugPrint("[FCM] No current user signed in. Token will sync upon session restoration.");
      }
    } catch (e) {
      debugPrint("[FCM] Token Registration Failed: $e");
    }
    return false;
  }

  /// Call this from a user gesture (button tap) to request notification permission.
  /// Required on iOS Safari PWAs where auto-prompting is blocked.
  Future<bool> requestPermissionAndRegister() async {
    try {
      NotificationSettings settings = await _messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
      if (settings.authorizationStatus == AuthorizationStatus.authorized ||
          settings.authorizationStatus == AuthorizationStatus.provisional) {
        await syncToken();
        return true;
      }
      return false;
    } catch (e) {
      debugPrint("[FCM] requestPermissionAndRegister error: $e");
      return false;
    }
  }

  /// Check if notification permission is already granted.
  Future<bool> isPermissionGranted() async {
    try {
      final settings = await _messaging.getNotificationSettings();
      return settings.authorizationStatus == AuthorizationStatus.authorized ||
             settings.authorizationStatus == AuthorizationStatus.provisional;
    } catch (_) {
      return false;
    }
  }

  void _handleIncomingAction(String? title, String? body, String? url, [String? imageUrl]) {
    if (!isDashboardStable) {
      debugPrint("[FCM] Dashboard not stable yet. Saving pending notification action.");
      _pendingAction = PendingNotificationAction(
        title: title ?? 'Notification Received',
        body: body ?? '',
        url: url,
        imageUrl: imageUrl,
      );
    } else {
      showNotificationPopup(
        title ?? 'Notification Received',
        body ?? '',
        url,
        imageUrl,
      );
    }
  }

  void _navigateToUrl(String? url) {
    if (url == null || url.isEmpty) return;
    if (url.startsWith('/')) {
      final context = rootNavigatorKey.currentContext;
      if (context != null) context.go(url);
    } else if (url.startsWith('http')) {
      launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    }
  }

  void showNotificationPopup(String title, String body, String? url, [String? imageUrl]) {
    final context = rootNavigatorKey.currentContext;
    if (context == null) return;

    showDialog(
      context: context,
      builder: (context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: GlassContainer(
            borderRadius: 24,
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (imageUrl != null && imageUrl.isNotEmpty) ...[
                      ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: CachedNetworkImage(
                          imageUrl: imageUrl,
                          fit: BoxFit.cover,
                          width: double.infinity,
                          height: 160,
                          placeholder: (context, url) => Container(
                            height: 160,
                            color: Colors.white.withValues(alpha: 0.05),
                            child: const Center(child: CircularProgressIndicator(color: Colors.cyanAccent, strokeWidth: 2)),
                          ),
                          errorWidget: (context, url, error) => const SizedBox.shrink(),
                        ),
                      ),
                      const SizedBox(height: 16),
                    ] else ...[
                      const Icon(Icons.notifications_active, color: Colors.cyanAccent, size: 48),
                      const SizedBox(height: 16),
                    ],
                    Text(
                      title,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        decoration: TextDecoration.none,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      body,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 15,
                        decoration: TextDecoration.none,
                      ),
                    ),
                    const SizedBox(height: 24),
                    Row(
                      children: [
                        Expanded(
                          child: TextButton(
                            onPressed: () => Navigator.pop(context),
                            child: const Text('Dismiss', style: TextStyle(color: Colors.white54)),
                          ),
                        ),
                        if (url != null && url.isNotEmpty)
                          Expanded(
                            child: FilledButton(
                              onPressed: () {
                                Navigator.pop(context);
                                _navigateToUrl(url);
                              },
                              style: FilledButton.styleFrom(backgroundColor: Colors.cyanAccent),
                              child: const Text('View Action', style: TextStyle(color: Colors.black)),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  try {
    if (!kIsWeb) {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
    }
    await Hive.initFlutter();
    if (!Hive.isBoxOpen('notifications_box')) {
      await Hive.openBox('notifications_box');
    }

    final data = message.data;
    final userId = data['user_id'];

    if (userId != null) {
      final newNotif = {
        'id': message.messageId ?? DateTime.now().millisecondsSinceEpoch.toString(),
        'user_id': userId,
        'title': message.notification?.title ?? data['title'] ?? 'No Title',
        'body': message.notification?.body ?? data['body'] ?? 'No Message',
        'type': data['type'] ?? 'system',
        'is_read': false,
        'created_at': (message.sentTime ?? DateTime.now()).toIso8601String(),
        'payload': data.isNotEmpty ? data : null,
      };

      final box = Hive.box('notifications_box');
      final key = 'notifs_$userId';
      final existingData = box.get(key) as String?;
      List<dynamic> list = [];
      if (existingData != null) {
        try {
          list = jsonDecode(existingData);
        } catch (_) {}
      }
      
      if (!list.any((n) => n['id'] == newNotif['id'])) {
        list.insert(0, newNotif);
        if (list.length > 100) list = list.sublist(0, 100);
        await box.put(key, jsonEncode(list));
      }
    }
  } catch (_) {}
}

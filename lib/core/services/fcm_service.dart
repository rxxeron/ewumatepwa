import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../theme/ewu_theme_extension.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import '../data/db/app_database.dart';
import '../data/sync/background_sync.dart';
import '../data/sync/sync_signals.dart';
import 'package:go_router/go_router.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../router/app_router.dart';
import '../widgets/glass_kit.dart';
import '../repositories/notification_repository.dart';
import '../models/notification.dart' as model;
import '../../firebase_options.dart';
import '../../main.dart';
import 'local_notification_scheduler.dart';
import 'notification_plugin.dart';

import 'package:permission_handler/permission_handler.dart';
import '../theme/app_colors.dart';
import '../widgets/ewu_campus.dart';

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

final fcmServiceProvider = Provider<FCMService>((ref) {
  final service = FCMService(ref);
  ref.onDispose(() => service.dispose());
  return service;
});

class FCMService {
  final Ref _ref;
  FirebaseMessaging get _messaging => FirebaseMessaging.instance;
  final SupabaseClient _supabase = Supabase.instance.client;
  final FlutterLocalNotificationsPlugin _localNotifications = NotificationPlugin.instance;
  
  StreamSubscription<String>? _tokenRefreshSub;
  StreamSubscription<RemoteMessage>? _onMessageSub;
  StreamSubscription<RemoteMessage>? _onMessageOpenedAppSub;

  void _showStatusChip(String message, {bool isError = false, bool isSuccess = false}) {
    if (kDebugMode) {
      debugPrint('[FCM Status] $message');
    }
  }

  bool isDashboardStable = false;
  PendingNotificationAction? _pendingAction;
  PendingNotificationAction? get pendingAction => _pendingAction;

  bool _isInitialized = false;
  final Completer<void> _initCompleter = Completer<void>();

  void clearPendingAction() {
    _pendingAction = null;
  }

  FCMService(this._ref);

  void _onLocalNotificationTap(NotificationResponse response) {
    final payload = response.payload;
    if (payload == null || payload.isEmpty) return;
    try {
      final data = jsonDecode(payload);
      final alertKey = data['alert_key'] as String?;
      if (alertKey != null && alertKey.isNotEmpty) {
        _ref.read(localNotificationSchedulerProvider).markAlertDelivered(alertKey);
      }
      // Slight delay to let any foreground screen state settle
      Future.delayed(const Duration(milliseconds: 200), () {
        _handleIncomingAction(data['title'], data['body'], data['url'], data['image']);
      });
    } catch (_) {}
  }

  Future<void> initialize() async {
    if (_isInitialized) return _initCompleter.future;
    _isInitialized = true;

    if (Firebase.apps.isEmpty) {
      _showStatusChip("FCM Init Bypassed: Firebase crashed. Error: ${globalFirebaseInitError ?? 'Unknown'}", isError: true);
      _initCompleter.complete();
      return;
    }
    if (kIsWeb) {
      _initBrowser();
      _initCompleter.complete();
      await syncToken();
      return;
    }
    
    try {
      // (Background handler is registered in main(), before runApp, as FlutterFire requires.)

      // Handle terminated-state notification tap (app was fully closed)
      final initialMessage = await FirebaseMessaging.instance.getInitialMessage();
      if (initialMessage != null) {
        // Add a 2.5 second delay to let the initial GoRouter splash/auth redirects fully settle
        Future.delayed(const Duration(milliseconds: 2500), () {
          final img = initialMessage.notification?.android?.imageUrl ?? 
                      initialMessage.notification?.apple?.imageUrl ?? 
                      (initialMessage.data['image'] as String?) ??
                      (initialMessage.data['image_url'] as String?);
          _handleIncomingAction(
            initialMessage.notification?.title,
            initialMessage.notification?.body,
            initialMessage.data['url'] as String?,
            img,
          );
        });
      }

      // 1. Local notifications: ONE shared init (NotificationPlugin) for this
      //    service and the reminder scheduler; each registers its tap listener.
      NotificationPlugin.addTapListener(_onLocalNotificationTap);
      await NotificationPlugin.ensureInitialized();
      await _messaging.setForegroundNotificationPresentationOptions(
        alert: true,
        badge: true,
        sound: true,
      );

      final settings = await _messaging.getNotificationSettings();

      if (settings.authorizationStatus == AuthorizationStatus.authorized) {
        // ignore: deprecated_member_use
        // ignore: deprecated_member_use
      // ignore: deprecated_member_use
      final token = await _messaging.getToken();
        if (token != null) {
          await _saveTokenToDatabase(token);
        }
      }
      
      // ignore: deprecated_member_use
      // ignore: deprecated_member_use
      _tokenRefreshSub = _messaging.onTokenRefresh.listen((t) => _saveTokenToDatabase(t));

      _onMessageSub = FirebaseMessaging.onMessage.listen((RemoteMessage message) {
        // Silent "data changed" message from sync-notify: pull, never show anything.
        if (message.data['type'] == 'sync' && message.notification == null) {
          SyncSignals.instance.request(reason: 'fcm ${message.data['scopes'] ?? ''}');
          return;
        }
        RemoteNotification? notification = message.notification;
        // A visible server notification usually means new rows in notifications: refresh them.
        if (notification != null) SyncSignals.instance.request(reason: 'fcm notification');
        if (notification != null) {
          final routingUrl = message.data['url'] as String?;
          final notifImage = message.notification?.android?.imageUrl ?? 
                             message.notification?.apple?.imageUrl ?? 
                             (message.data['image'] as String?) ??
                             (message.data['image_url'] as String?);
          final alertKey = (message.data['alert_key'] ?? '').toString();

          // Anti-Duplication: If this exact alert was handled locally, suppress duplicate push!
          if (alertKey.isNotEmpty) {
            final scheduler = _ref.read(localNotificationSchedulerProvider);
            if (scheduler.isRecentlyScheduledOrDelivered(alertKey)) {
              if (kDebugMode) {
                debugPrint('[FCM] Suppressed duplicate push alert: $alertKey (local alarm active/handled)');
              }
              return;
            }
          }
          
          // Save locally
          try {
            final userId = _supabase.auth.currentUser?.id;
            if (userId != null) {
              final newNotif = model.Notification(
                id: message.messageId ?? DateTime.now().millisecondsSinceEpoch.toString(),
                userId: userId,
                title: notification.title ?? 'No Title',
                body: notification.body ?? 'No Message',
                type: message.data['type'] ?? 'system',
                isRead: false,
                createdAt: message.sentTime ?? DateTime.now(),
                payload: message.data.isNotEmpty ? message.data : null,
              );
              _ref.read(notificationRepositoryProvider).saveLocalNotification(newNotif);
            }
          } catch (_) {}

          final scheduler = _ref.read(localNotificationSchedulerProvider);
          final notifId = alertKey.isNotEmpty ? scheduler.getNotificationId(alertKey) : notification.hashCode;

          // Notification is delivered via FCM to the device, mark it delivered locally and in telemetry
          if (alertKey.isNotEmpty) {
            scheduler.markAlertDelivered(alertKey);
          }

          _localNotifications.show(
            id: notifId,
            title: notification.title,
            body: notification.body,
            notificationDetails: NotificationDetails(
              android: AndroidNotificationDetails(
                'ewumate_high_priority_reminders_v2',
                'Task Reminders (V2)',
                channelDescription: 'Notifications for class and task timing',
                icon: '@drawable/ic_notification',
                importance: Importance.max,
                priority: Priority.high,
                tag: alertKey.isNotEmpty ? alertKey : null,
              ),
              iOS: const DarwinNotificationDetails(presentAlert: true, presentSound: true),
            ),
            payload: jsonEncode({'title': notification.title, 'body': notification.body, 'url': routingUrl, 'image': notifImage, 'alert_key': alertKey}),
          );
        }
      });

      _onMessageOpenedAppSub = FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
        // Add 800ms delay to let the app resume and route state settle perfectly
        Future.delayed(const Duration(milliseconds: 800), () {
          final img = message.notification?.android?.imageUrl ?? 
                      message.notification?.apple?.imageUrl ?? 
                      (message.data['image'] as String?) ??
                      (message.data['image_url'] as String?);
          _handleIncomingAction(
            message.notification?.title, 
            message.notification?.body, 
            message.data['url'] as String?,
            img,
          );
        });
      });
    } catch (e) {
      _showStatusChip("FCM Initialization Failed: $e", isError: true);
      debugPrint('[FCM] Initialization Error: $e');
    } finally {
      if (!_initCompleter.isCompleted) {
        _initCompleter.complete();
      }
    }
  }

  static const _vapidKey = 'BO0Po4qenG7jOO_N-TIl1Ers3m46ehFoPthGQJ__Wxz9hjfuNtLNu6lqDsM_Cndjw6AADbo_x-E4K3Nu9mr_dI8';

  // ignore: deprecated_member_use
  Future<String?> _token() => _messaging.getToken(vapidKey: kIsWeb ? _vapidKey : null);

  /// Allowed already? Never asks.
  Future<bool> isPermissionGranted() async {
    if (Firebase.apps.isEmpty) return false;
    try {
      final status = (await _messaging.getNotificationSettings()).authorizationStatus;
      return status == AuthorizationStatus.authorized || status == AuthorizationStatus.provisional;
    } catch (_) {
      return false;
    }
  }

  /// The website: a tapped notification reopens it with the message in the
  /// address (firebase-messaging-sw.js); one that arrives while it is open is
  /// shown as a popup.
  void _initBrowser() {
    final q = Uri.base.queryParameters;
    final title = q['notif_title'];
    if (title != null && title.isNotEmpty) {
      Future.delayed(const Duration(seconds: 2), () => _handleIncomingAction(title, q['notif_body'], q['notif_url'], q['notif_image']));
    }
    try {
      // ignore: deprecated_member_use
      _tokenRefreshSub = _messaging.onTokenRefresh.listen(_saveTokenToDatabase);
      _onMessageSub = FirebaseMessaging.onMessage.listen((message) {
        SyncSignals.instance.request(reason: 'fcm');
        final data = message.data;
        final title = message.notification?.title ?? data['title'] as String?;
        if (title == null) return; // A silent "data changed" message.
        showNotificationPopup(
          title,
          message.notification?.body ?? data['body'] as String? ?? '',
          (data['url'] ?? data['link']) as String?,
          (data['image'] ?? data['image_url'] ?? data['imageUrl']) as String?,
        );
      });
    } catch (e) {
      if (kDebugMode) debugPrint('[FCM] This browser has no push: $e');
    }
  }

  static const _savedTokenKey = 'fcm_saved_token';
  Future<void>? _saveInFlight;

  /// Saves the token at most once per (user, token): previously it was written
  /// ~6 times per launch from different call sites.
  Future<void> _saveTokenToDatabase(String token) {
    return _saveInFlight ??= _doSaveToken(token).whenComplete(() => _saveInFlight = null);
  }

  Future<void> _doSaveToken(String token) async {
    final user = _supabase.auth.currentUser;
    if (user == null) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final prefix = '${user.id}|$token|';
      final saved = prefs.getString(_savedTokenKey) ?? '';
      if (saved.startsWith(prefix)) {
        final ts = int.tryParse(saved.substring(prefix.length)) ?? 0;
        if (DateTime.now().millisecondsSinceEpoch - ts < const Duration(hours: 24).inMilliseconds) {
          return;
        }
      }
      final platform = kIsWeb ? 'web' : (Platform.isAndroid ? 'android' : (Platform.isIOS ? 'ios' : 'unknown'));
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
      await prefs.setString(_savedTokenKey, '$prefix${DateTime.now().millisecondsSinceEpoch}');
      if (kDebugMode) debugPrint("[FCM] Token saved for platform $platform");
    } catch (e) {
      if (kDebugMode) debugPrint("[FCM] Token Registration Failed: $e");
    }
  }

  /// Make sure the current token is registered (no-op when it already is).
  Future<void> syncToken() async {
    if (Firebase.apps.isEmpty) return;
    // Asking a browser for a token would show its permission question.
    if (kIsWeb && !await isPermissionGranted()) return;
    try {
      await _initCompleter.future;
      final token = await _token();
      if (token != null) await _saveTokenToDatabase(token);
    } catch (e) {
      if (kDebugMode) debugPrint("[FCM] syncToken error: $e");
    }
  }

  /// Sign-out: stop server pushes for this device's token, so the next account
  /// signed in on this phone does not receive the previous one's notifications.
  Future<void> deleteTokenOnSignOut() async {
    if (Firebase.apps.isEmpty) return;
    if (kIsWeb && !await isPermissionGranted()) return;
    try {
      final token = await _token();
      if (token != null) await _supabase.from('fcm_tokens').delete().eq('token', token);
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_savedTokenKey);
    } catch (e) {
      if (kDebugMode) debugPrint("[FCM] token delete on sign-out failed: $e");
    }
  }

  Future<bool> promptNotificationPermission({
    BuildContext? context,
    bool showSettingsDialog = true,
  }) async {
    if (Firebase.apps.isEmpty) {
      _showStatusChip("Cannot prompt: Firebase not active. Error: ${globalFirebaseInitError ?? 'Unknown'}", isError: true);
      return false;
    }
    try {
      _showStatusChip("Requesting notification permission...");
      NotificationSettings settings = await _messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
      if (settings.authorizationStatus == AuthorizationStatus.authorized ||
          settings.authorizationStatus == AuthorizationStatus.provisional) {
        _showStatusChip("Permission granted! Syncing...", isSuccess: true);
        await syncToken();
        return true;
      } else if (showSettingsDialog && !kIsWeb) {
        _showStatusChip("Permission denied. Redirecting to settings...", isError: true);
        await openAppSettings();
        // Since we don't know immediately if they granted it in settings, 
        // we leave syncToken to the AppLifecycleState or they can click banner again.
      } else {
        _showStatusChip("Permission denied by user.", isError: true);
      }
    } catch (e) {
      _showStatusChip("Permission Request Error: $e", isError: true);
      if (kDebugMode) debugPrint("[FCM] promptNotificationPermission error: $e");
    }
    return false;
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
                            color: context.ewuColors.textPrimary.withValues(alpha: 0.05),
                            child: const EwuLoading(),
                          ),
                          errorWidget: (context, url, error) => const SizedBox.shrink(),
                        ),
                      ),
                      const SizedBox(height: 16),
                    ] else ...[
                      Icon(Icons.notifications_active, color: context.ewuColors.accent, size: 48),
                      const SizedBox(height: 16),
                    ],
                    Text(
                      title,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: context.ewuColors.textPrimary,
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        decoration: TextDecoration.none,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      body,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: context.ewuColors.textSecondary,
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
                            child: Text('Dismiss', style: TextStyle(color: context.ewuColors.textMuted)),
                          ),
                        ),
                        if (url != null && url.isNotEmpty)
                          Expanded(
                            child: FilledButton(
                              onPressed: () {
                                Navigator.pop(context);
                                _navigateToUrl(url);
                              },
                              style: FilledButton.styleFrom(backgroundColor: context.ewuColors.accent),
                              child: Text('View Action', style: TextStyle(color: AppColors.onAccent)),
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

  void dispose() {
    _tokenRefreshSub?.cancel();
    _onMessageSub?.cancel();
    _onMessageOpenedAppSub?.cancel();
  }
}

/// Runs in a separate isolate when a message arrives while the app is in the
/// background or closed. Uses only the isolate-safe local database (Hive must
/// not be opened from two isolates).
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
    }
    final data = message.data;

    final alertKey = (data['alert_key'] ?? '').toString();
    if (alertKey.isNotEmpty) {
      // Lets the reminder scheduler suppress its own duplicate of this alert.
      final db = AppDatabase();
      try {
        final raw = await db.getValue('delivered_alert_keys');
        final delivered = raw == null ? <String, dynamic>{} : Map<String, dynamic>.from(jsonDecode(raw) as Map);
        delivered[alertKey] = DateTime.now().toIso8601String();
        await db.setValue('delivered_alert_keys', jsonEncode(delivered));
      } finally {
        await db.close();
      }
    }

    // Silent change notice, or a visible notification (= new notification row): pull now.
    await runBackgroundSync();
  } catch (_) {}
}

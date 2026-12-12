import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'app.dart';
import 'features/auth/providers/auth_controller.dart';
import 'features/notifications/data/push_notification_service.dart';
import 'features/notifications/providers/push_providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Optional Firebase initialization: never blocks app startup when
  // google-services.json is absent (CI, local dev without Firebase secrets).
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp();
    }
    if (Firebase.apps.isNotEmpty) {
      FirebaseMessaging.onBackgroundMessage(kheyalFirebaseBackgroundHandler);
    }
  } catch (_) {
    // Firebase absent on this build — PushNotificationService degrades safely.
  }

  runApp(
    ProviderScope(
      overrides: [
        beforeLogoutHookProvider.overrideWith(
          (ref) => () async {
            await ref
                .read(pushNotificationControllerProvider.notifier)
                .unregisterAndRotateOnLogout();
          },
        ),
      ],
      child: const KheyalApp(),
    ),
  );
}

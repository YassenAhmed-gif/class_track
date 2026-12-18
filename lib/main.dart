import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'app.dart';
import 'core/services/firebase_diagnostics_service.dart';
import 'core/services/firebase_providers.dart';
import 'firebase_options.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final options = DefaultFirebaseOptions.currentPlatform;
  final hasPlaceholder =
      FirebaseDiagnosticsService.hasPlaceholderOptions(options);
  var initialized = false;
  var appCheckActivated = false;
  String? initError;
  String? appCheckError;

  try {
    await Firebase.initializeApp(options: options);
    initialized = true;
  } catch (e) {
    initError = e.toString();
    debugPrint('Firebase initialization failed: $e');
  }

  if (initialized) {
    if (DefaultFirebaseOptions.useFirebaseEmulator) {
      const host = DefaultFirebaseOptions.emulatorHost;
      try {
        await FirebaseAuth.instance.useAuthEmulator(host, 9099);
        FirebaseFirestore.instance.useFirestoreEmulator(host, 8080);
        FirebaseFunctions.instance.useFunctionsEmulator(host, 5001);
        await FirebaseStorage.instance.useStorageEmulator(host, 9199);
      } catch (e) {
        initialized = false;
        initError = 'Failed to configure Firebase emulator ($host): $e';
        debugPrint(initError);
      }
    } else if (kIsWeb) {
      // Web App Check requires a reCAPTCHA v3 / Enterprise site key.
      // Calling activate() without webProvider throws ArgumentError on web.
      appCheckError =
          'Skipped on web (no reCAPTCHA site key configured).';
    } else {
      // Activate Firebase App Check in live native mobile builds.
      try {
        await FirebaseAppCheck.instance.activate(
          androidProvider: kReleaseMode
              ? AndroidProvider.playIntegrity
              : AndroidProvider.debug,
          appleProvider:
              kReleaseMode ? AppleProvider.appAttest : AppleProvider.debug,
        );
        appCheckActivated = true;
      } catch (e) {
        appCheckError = e.toString();
        debugPrint('Firebase App Check activation skipped or failed: $e');
      }
    }
  }

  final initStatus = FirebaseInitStatus(
    initialized: initialized,
    projectId: options.projectId,
    appId: options.appId,
    usingEmulator: DefaultFirebaseOptions.useFirebaseEmulator,
    emulatorHost: DefaultFirebaseOptions.emulatorHost,
    appCheckActivated: appCheckActivated,
    initError: initError,
    appCheckError: appCheckError,
    hasPlaceholderConfig: hasPlaceholder,
  );

  runApp(
    ProviderScope(
      overrides: [
        firebaseInitStatusProvider.overrideWithValue(initStatus),
      ],
      child: const ClassTrackApp(),
    ),
  );
}

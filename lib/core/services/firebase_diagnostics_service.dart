import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:equatable/equatable.dart';
import 'package:firebase_ai/firebase_ai.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_storage/firebase_storage.dart';
import '../constants/app_constants.dart';

enum FirebaseCheckStatus { pass, warn, fail, skipped }

class FirebaseInitStatus extends Equatable {
  const FirebaseInitStatus({
    required this.initialized,
    required this.projectId,
    required this.appId,
    required this.usingEmulator,
    required this.emulatorHost,
    required this.appCheckActivated,
    this.initError,
    this.appCheckError,
    this.hasPlaceholderConfig = false,
  });

  final bool initialized;
  final String projectId;
  final String appId;
  final bool usingEmulator;
  final String emulatorHost;
  final bool appCheckActivated;
  final String? initError;
  final String? appCheckError;
  final bool hasPlaceholderConfig;

  @override
  List<Object?> get props => [
        initialized,
        projectId,
        appId,
        usingEmulator,
        emulatorHost,
        appCheckActivated,
        initError,
        appCheckError,
        hasPlaceholderConfig,
      ];
}

class FirebaseCheckResult extends Equatable {
  const FirebaseCheckResult({
    required this.service,
    required this.status,
    required this.summary,
    this.details,
    this.latencyMs,
  });

  final String service;
  final FirebaseCheckStatus status;
  final String summary;
  final String? details;
  final int? latencyMs;

  @override
  List<Object?> get props => [service, status, summary, details, latencyMs];
}

class FirebaseDiagnosticsReport extends Equatable {
  const FirebaseDiagnosticsReport({
    required this.checkedAt,
    required this.results,
  });

  final DateTime checkedAt;
  final List<FirebaseCheckResult> results;

  bool get hasFailures =>
      results.any((r) => r.status == FirebaseCheckStatus.fail);

  bool get hasWarnings =>
      results.any((r) => r.status == FirebaseCheckStatus.warn);

  int get passCount =>
      results.where((r) => r.status == FirebaseCheckStatus.pass).length;

  @override
  List<Object?> get props => [checkedAt, results];
}

class FirebaseDiagnosticsService {
  const FirebaseDiagnosticsService({
    required this.initStatus,
    this.auth,
    this.firestore,
    this.functions,
    this.storage,
  });

  final FirebaseInitStatus initStatus;
  final FirebaseAuth? auth;
  final FirebaseFirestore? firestore;
  final FirebaseFunctions? functions;
  final FirebaseStorage? storage;

  /// Detects placeholder credentials commonly left before running FlutterFire CLI.
  static bool hasPlaceholderOptions(FirebaseOptions options) {
    final key = options.apiKey.toUpperCase();
    final appId = options.appId;
    final sender = options.messagingSenderId;
    return key.contains('RUN_FLUTTERFIRE') ||
        key.contains('PLACEHOLDER') ||
        key.trim().isEmpty ||
        appId.contains('000000000000') ||
        sender == '000000000000' ||
        sender.trim().isEmpty;
  }

  /// Categorizes Firestore errors into clear pass/warn/fail results.
  static FirebaseCheckResult classifyFirestoreError({
    required String code,
    required String? message,
    required int latencyMs,
    bool isSignedIn = false,
    String? probedPath,
  }) {
    switch (code) {
      case 'permission-denied':
        return FirebaseCheckResult(
          service: 'Cloud Firestore',
          status: FirebaseCheckStatus.warn,
          summary: isSignedIn
              ? 'Reachable (security rules denied signed-in read)'
              : 'Reachable (security rules rejected anonymous probe)',
          details: isSignedIn
              ? 'Firestore denied reading ${probedPath ?? "user document"}. '
                  'Check your Firestore Security Rules on this project. '
                  '${message ?? ""}'
                  .trim()
              : (message ?? 'Sign in to verify authenticated document reads.'),
          latencyMs: latencyMs,
        );
      case 'not-found':
        return FirebaseCheckResult(
          service: 'Cloud Firestore',
          status: FirebaseCheckStatus.fail,
          summary: 'Firestore database not found',
          details:
              'Create the default Firestore database in Firebase Console. ${message ?? ''}'
                  .trim(),
          latencyMs: latencyMs,
        );
      case 'unavailable':
      case 'deadline-exceeded':
        return FirebaseCheckResult(
          service: 'Cloud Firestore',
          status: FirebaseCheckStatus.fail,
          summary: 'Cannot reach Cloud Firestore',
          details: message ?? 'Check internet connection or emulator host.',
          latencyMs: latencyMs,
        );
      default:
        return FirebaseCheckResult(
          service: 'Cloud Firestore',
          status: FirebaseCheckStatus.fail,
          summary: 'Firestore check failed ($code)',
          details: message,
          latencyMs: latencyMs,
        );
    }
  }

  /// Categorizes Cloud Functions errors into clear pass/warn/fail results.
  static FirebaseCheckResult classifyFunctionsError({
    required String code,
    required String? message,
    required int latencyMs,
  }) {
    switch (code) {
      case 'not-found':
        return FirebaseCheckResult(
          service: 'Cloud Functions (Optional)',
          status: FirebaseCheckStatus.warn,
          summary:
              'Optional function "${AppConstants.fnGetServerTime}" is not deployed',
          details:
              'Core features (Auth, Classes, Sessions, Attendance, Quizzes) now run '
              'directly on Firestore. Cloud Functions are only needed for AI Quiz generation.',
          latencyMs: latencyMs,
        );
      case 'unauthenticated':
      case 'permission-denied':
        return FirebaseCheckResult(
          service: 'Cloud Functions (Optional)',
          status: FirebaseCheckStatus.warn,
          summary: 'Reachable (blocked by auth or App Check: $code)',
          details: message,
          latencyMs: latencyMs,
        );
      case 'unavailable':
      case 'deadline-exceeded':
        return FirebaseCheckResult(
          service: 'Cloud Functions (Optional)',
          status: FirebaseCheckStatus.warn,
          summary: 'Cloud Functions unreachable',
          details:
              'Core features still work directly on Firestore. ${message ?? ""}'
                  .trim(),
          latencyMs: latencyMs,
        );
      case 'internal':
        return FirebaseCheckResult(
          service: 'Cloud Functions (Optional)',
          status: FirebaseCheckStatus.warn,
          summary: 'Optional "${AppConstants.fnGetServerTime}" not available',
          details:
              'Core features (Auth, Classes, Sessions, Attendance, Quizzes) now run '
              'directly on Firestore without Cloud Functions. On web, "internal" usually '
              'means the function is not deployed or lacks CORS headers (only needed for AI Quiz).',
          latencyMs: latencyMs,
        );
      default:
        return FirebaseCheckResult(
          service: 'Cloud Functions (Optional)',
          status: FirebaseCheckStatus.warn,
          summary: 'Functions check returned $code',
          details: message,
          latencyMs: latencyMs,
        );
    }
  }

  Future<FirebaseDiagnosticsReport> runAllChecks() async {
    final results = <FirebaseCheckResult>[
      _checkCore(),
      _checkAppCheck(),
    ];

    if (!initStatus.initialized) {
      for (final name in const [
        'Firebase Auth',
        'Cloud Firestore',
        'Cloud Functions',
        'Firebase Storage',
        'Firebase AI Logic',
      ]) {
        results.add(
          FirebaseCheckResult(
            service: name,
            status: FirebaseCheckStatus.skipped,
            summary: 'Skipped because Firebase Core failed to initialize',
          ),
        );
      }
      return FirebaseDiagnosticsReport(
        checkedAt: DateTime.now(),
        results: results,
      );
    }

    final liveChecks = await Future.wait([
      _checkAuth(),
      _checkFirestore(),
      _checkFunctions(),
      _checkStorage(),
      _checkFirebaseAi(),
    ]);
    results.addAll(liveChecks);

    return FirebaseDiagnosticsReport(
      checkedAt: DateTime.now(),
      results: results,
    );
  }

  FirebaseCheckResult _checkCore() {
    if (!initStatus.initialized) {
      return FirebaseCheckResult(
        service: 'Firebase Core',
        status: FirebaseCheckStatus.fail,
        summary: 'Initialization failed',
        details: initStatus.initError ?? 'Unknown Firebase.initializeApp error.',
      );
    }
    if (initStatus.hasPlaceholderConfig) {
      return FirebaseCheckResult(
        service: 'Firebase Core',
        status: FirebaseCheckStatus.fail,
        summary: 'Placeholder credentials detected',
        details:
            'Run `flutterfire configure --project=${initStatus.projectId}` to regenerate lib/firebase_options.dart.',
      );
    }
    final mode = initStatus.usingEmulator
        ? 'Emulator (${initStatus.emulatorHost})'
        : 'Live Cloud';
    return FirebaseCheckResult(
      service: 'Firebase Core',
      status: FirebaseCheckStatus.pass,
      summary: 'Initialized • ${initStatus.projectId}',
      details: 'Mode: $mode\nApp ID: ${initStatus.appId}',
    );
  }

  FirebaseCheckResult _checkAppCheck() {
    if (initStatus.usingEmulator) {
      return const FirebaseCheckResult(
        service: 'Firebase App Check',
        status: FirebaseCheckStatus.skipped,
        summary: 'Skipped in emulator mode',
      );
    }
    if (!initStatus.initialized) {
      return const FirebaseCheckResult(
        service: 'Firebase App Check',
        status: FirebaseCheckStatus.skipped,
        summary: 'Skipped because Firebase Core failed to initialize',
      );
    }
    if (initStatus.appCheckActivated) {
      return const FirebaseCheckResult(
        service: 'Firebase App Check',
        status: FirebaseCheckStatus.pass,
        summary: 'Activated',
      );
    }
    return FirebaseCheckResult(
      service: 'Firebase App Check',
      status: FirebaseCheckStatus.warn,
      summary: 'Activation failed or skipped',
      details: initStatus.appCheckError,
    );
  }

  Future<FirebaseCheckResult> _checkAuth() async {
    final instance = auth;
    if (instance == null) {
      return const FirebaseCheckResult(
        service: 'Firebase Auth',
        status: FirebaseCheckStatus.skipped,
        summary: 'FirebaseAuth instance unavailable',
      );
    }
    final sw = Stopwatch()..start();
    try {
      final user = instance.currentUser;
      // Harmless network round-trip verifying API key and Auth reachability.
      await instance.fetchSignInMethodsForEmail(
        'classtrack-probe@example.invalid',
      );
      sw.stop();
      final userInfo = user == null
          ? 'Not signed in'
          : 'Signed in as ${user.email ?? user.uid}';
      return FirebaseCheckResult(
        service: 'Firebase Auth',
        status: FirebaseCheckStatus.pass,
        summary: 'Reachable ($userInfo)',
        latencyMs: sw.elapsedMilliseconds,
      );
    } on FirebaseAuthException catch (e) {
      sw.stop();
      if (e.code == 'invalid-email' ||
          e.code == 'user-not-found' ||
          e.code == 'operation-not-allowed') {
        final isDisabled = e.code == 'operation-not-allowed';
        return FirebaseCheckResult(
          service: 'Firebase Auth',
          status:
              isDisabled ? FirebaseCheckStatus.fail : FirebaseCheckStatus.warn,
          summary: isDisabled
              ? 'Email/Password sign-in is disabled in Firebase Console'
              : 'Auth reachable (${e.code})',
          details: e.message,
          latencyMs: sw.elapsedMilliseconds,
        );
      }
      return FirebaseCheckResult(
        service: 'Firebase Auth',
        status: FirebaseCheckStatus.fail,
        summary: 'Auth check failed (${e.code})',
        details: e.message,
        latencyMs: sw.elapsedMilliseconds,
      );
    } catch (e) {
      sw.stop();
      return FirebaseCheckResult(
        service: 'Firebase Auth',
        status: FirebaseCheckStatus.fail,
        summary: 'Unexpected Auth error',
        details: e.toString(),
        latencyMs: sw.elapsedMilliseconds,
      );
    }
  }

  Future<FirebaseCheckResult> _checkFirestore() async {
    final instance = firestore;
    if (instance == null) {
      return const FirebaseCheckResult(
        service: 'Cloud Firestore',
        status: FirebaseCheckStatus.skipped,
        summary: 'FirebaseFirestore instance unavailable',
      );
    }
    final sw = Stopwatch()..start();
    final uid = auth?.currentUser?.uid;
    final probedPath =
        uid != null ? '${AppConstants.usersCollection}/$uid' : '_health_check/ping';
    try {
      if (uid != null) {
        final snap = await instance
            .collection(AppConstants.usersCollection)
            .doc(uid)
            .get(const GetOptions(source: Source.server))
            .timeout(const Duration(seconds: 10));
        sw.stop();
        return FirebaseCheckResult(
          service: 'Cloud Firestore',
          status: snap.exists
              ? FirebaseCheckStatus.pass
              : FirebaseCheckStatus.warn,
          summary: snap.exists
              ? 'Connected • user profile document read succeeded'
              : 'Connected • signed-in user profile doc not found',
          details: 'Doc: $probedPath',
          latencyMs: sw.elapsedMilliseconds,
        );
      }

      await instance
          .collection('_health_check')
          .doc('ping')
          .get(const GetOptions(source: Source.server))
          .timeout(const Duration(seconds: 10));
      sw.stop();
      return FirebaseCheckResult(
        service: 'Cloud Firestore',
        status: FirebaseCheckStatus.pass,
        summary: 'Connected • server read succeeded',
        latencyMs: sw.elapsedMilliseconds,
      );
    } on FirebaseException catch (e) {
      sw.stop();
      return classifyFirestoreError(
        code: e.code,
        message: e.message,
        latencyMs: sw.elapsedMilliseconds,
        isSignedIn: uid != null,
        probedPath: probedPath,
      );
    } catch (e) {
      sw.stop();
      return FirebaseCheckResult(
        service: 'Cloud Firestore',
        status: FirebaseCheckStatus.fail,
        summary: 'Firestore request failed or timed out',
        details: e.toString(),
        latencyMs: sw.elapsedMilliseconds,
      );
    }
  }

  Future<FirebaseCheckResult> _checkFunctions() async {
    final instance = functions;
    if (instance == null) {
      return const FirebaseCheckResult(
        service: 'Cloud Functions',
        status: FirebaseCheckStatus.skipped,
        summary: 'FirebaseFunctions instance unavailable',
      );
    }
    final sw = Stopwatch()..start();
    try {
      final callable = instance.httpsCallable(
        AppConstants.fnGetServerTime,
        options: HttpsCallableOptions(timeout: const Duration(seconds: 10)),
      );
      final result = await callable.call<dynamic>();
      sw.stop();
      final data = result.data is Map
          ? Map<String, dynamic>.from(result.data as Map)
          : <String, dynamic>{};
      final serverMillis = (data['serverTimeMillis'] as num?)?.toInt();
      final offsetDetail = serverMillis != null
          ? 'Server time: ${DateTime.fromMillisecondsSinceEpoch(serverMillis).toUtc().toIso8601String()}'
          : 'Function responded without serverTimeMillis.';
      return FirebaseCheckResult(
        service: 'Cloud Functions (Optional)',
        status: FirebaseCheckStatus.pass,
        summary: '${AppConstants.fnGetServerTime} responded',
        details: offsetDetail,
        latencyMs: sw.elapsedMilliseconds,
      );
    } on FirebaseFunctionsException catch (e) {
      sw.stop();
      return classifyFunctionsError(
        code: e.code,
        message: e.message,
        latencyMs: sw.elapsedMilliseconds,
      );
    } catch (e) {
      sw.stop();
      return FirebaseCheckResult(
        service: 'Cloud Functions',
        status: FirebaseCheckStatus.fail,
        summary: 'Cloud Functions request failed',
        details: e.toString(),
        latencyMs: sw.elapsedMilliseconds,
      );
    }
  }

  Future<FirebaseCheckResult> _checkStorage() async {
    final instance = storage;
    if (instance == null) {
      return const FirebaseCheckResult(
        service: 'Firebase Storage',
        status: FirebaseCheckStatus.skipped,
        summary: 'FirebaseStorage instance unavailable',
      );
    }
    final sw = Stopwatch()..start();
    try {
      await instance
          .ref('_health_check/ping')
          .getMetadata()
          .timeout(const Duration(seconds: 10));
      sw.stop();
      return FirebaseCheckResult(
        service: 'Firebase Storage',
        status: FirebaseCheckStatus.pass,
        summary: 'Connected • bucket ${instance.bucket}',
        latencyMs: sw.elapsedMilliseconds,
      );
    } on FirebaseException catch (e) {
      sw.stop();
      if (e.code == 'object-not-found') {
        return FirebaseCheckResult(
          service: 'Firebase Storage',
          status: FirebaseCheckStatus.pass,
          summary: 'Reachable • bucket ${instance.bucket}',
          latencyMs: sw.elapsedMilliseconds,
        );
      }
      if (e.code == 'unauthorized' || e.code == 'unauthenticated') {
        return FirebaseCheckResult(
          service: 'Firebase Storage',
          status: FirebaseCheckStatus.warn,
          summary: 'Reachable (rules require auth: ${e.code})',
          details: 'Bucket: ${instance.bucket}',
          latencyMs: sw.elapsedMilliseconds,
        );
      }
      return FirebaseCheckResult(
        service: 'Firebase Storage',
        status: FirebaseCheckStatus.fail,
        summary: 'Storage check failed (${e.code})',
        details: e.message ?? 'Bucket: ${instance.bucket}',
        latencyMs: sw.elapsedMilliseconds,
      );
    } catch (e) {
      sw.stop();
      return FirebaseCheckResult(
        service: 'Firebase Storage',
        status: FirebaseCheckStatus.fail,
        summary: 'Storage request failed or timed out',
        details: e.toString(),
        latencyMs: sw.elapsedMilliseconds,
      );
    }
  }

  Future<FirebaseCheckResult> _checkFirebaseAi() async {
    final sw = Stopwatch()..start();
    try {
      final model = FirebaseAI.googleAI(auth: auth).generativeModel(
        model: 'gemini-2.5-flash',
      );
      final response = await model
          .generateContent([Content.text('Reply with OK')])
          .timeout(const Duration(seconds: 15));
      sw.stop();
      final reply = (response.text ?? '').trim();
      return FirebaseCheckResult(
        service: 'Firebase AI Logic',
        status: FirebaseCheckStatus.pass,
        summary: 'Connected • Gemini responded (${reply.isEmpty ? 'empty' : reply})',
        details: 'Model: gemini-2.5-flash (Gemini Developer API)',
        latencyMs: sw.elapsedMilliseconds,
      );
    } catch (e) {
      sw.stop();
      final msg = e.toString();
      final lower = msg.toLowerCase();
      final notEnabled = lower.contains('not been enabled') ||
          lower.contains('api has not been used') ||
          lower.contains('permission_denied') ||
          lower.contains('403');
      return FirebaseCheckResult(
        service: 'Firebase AI Logic',
        status: FirebaseCheckStatus.fail,
        summary: notEnabled
            ? 'Not enabled in Firebase Console yet'
            : 'Firebase AI Logic check failed',
        details: notEnabled
            ? 'Open Firebase Console → ${initStatus.projectId} → AI Logic → '
                'Get started → select "Gemini Developer API".\n$msg'
            : msg,
        latencyMs: sw.elapsedMilliseconds,
      );
    }
  }
}

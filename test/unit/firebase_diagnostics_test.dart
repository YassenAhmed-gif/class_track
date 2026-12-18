import 'package:class_track/core/routing/app_router.dart';
import 'package:class_track/core/services/firebase_diagnostics_service.dart';
import 'package:class_track/data/models/user_profile.dart';
import 'package:class_track/firebase_options.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('FirebaseDiagnosticsService', () {
    test('detects placeholder FirebaseOptions', () {
      const placeholder = FirebaseOptions(
        apiKey: 'RUN_FLUTTERFIRE_CONFIGURE_FOR_CLASSTRACK_2962A',
        appId: '1:000000000000:android:classtrack2962a',
        messagingSenderId: '000000000000',
        projectId: 'classtrack-2962a',
      );
      expect(
        FirebaseDiagnosticsService.hasPlaceholderOptions(placeholder),
        isTrue,
      );
    });

    test('real DefaultFirebaseOptions contain no placeholders', () {
      for (final opts in const [
        DefaultFirebaseOptions.web,
        DefaultFirebaseOptions.android,
        DefaultFirebaseOptions.ios,
        DefaultFirebaseOptions.macos,
        DefaultFirebaseOptions.windows,
      ]) {
        expect(
          FirebaseDiagnosticsService.hasPlaceholderOptions(opts),
          isFalse,
          reason: 'Placeholder found in ${opts.appId}',
        );
      }
    });

    test('classifies Firestore errors accurately', () {
      expect(
        FirebaseDiagnosticsService.classifyFirestoreError(
          code: 'permission-denied',
          message: 'Missing permissions',
          latencyMs: 120,
        ).status,
        FirebaseCheckStatus.warn,
      );
      expect(
        FirebaseDiagnosticsService.classifyFirestoreError(
          code: 'not-found',
          message: 'Database missing',
          latencyMs: 80,
        ).status,
        FirebaseCheckStatus.fail,
      );
      expect(
        FirebaseDiagnosticsService.classifyFirestoreError(
          code: 'unavailable',
          message: 'Offline',
          latencyMs: 250,
        ).status,
        FirebaseCheckStatus.fail,
      );
    });

    test('classifies Cloud Functions errors accurately', () {
      expect(
        FirebaseDiagnosticsService.classifyFunctionsError(
          code: 'not-found',
          message: 'NOT_FOUND',
          latencyMs: 150,
        ).status,
        FirebaseCheckStatus.warn,
      );
      expect(
        FirebaseDiagnosticsService.classifyFunctionsError(
          code: 'internal',
          message: 'internal',
          latencyMs: 180,
        ).status,
        FirebaseCheckStatus.warn,
      );
      expect(
        FirebaseDiagnosticsService.classifyFunctionsError(
          code: 'unauthenticated',
          message: 'Sign in required',
          latencyMs: 90,
        ).status,
        FirebaseCheckStatus.warn,
      );
      expect(
        FirebaseDiagnosticsService.classifyFunctionsError(
          code: 'unavailable',
          message: 'Offline',
          latencyMs: 200,
        ).status,
        FirebaseCheckStatus.warn,
      );
    });

    test('runAllChecks skips live services when Core init failed', () async {
      const service = FirebaseDiagnosticsService(
        initStatus: FirebaseInitStatus(
          initialized: false,
          projectId: 'classtrack-2962a',
          appId: '1:1045470122650:android:f66a0d7ab378119d3fc523',
          usingEmulator: false,
          emulatorHost: '10.0.2.2',
          appCheckActivated: false,
          initError: 'boom',
        ),
      );

      final report = await service.runAllChecks();
      expect(report.hasFailures, isTrue);
      expect(report.results.first.service, 'Firebase Core');
      expect(report.results.first.status, FirebaseCheckStatus.fail);
      expect(
        report.results
            .where((r) => r.service != 'Firebase Core')
            .every((r) => r.status == FirebaseCheckStatus.skipped),
        isTrue,
      );
    });
  });

  group('resolveAppRedirect for /firebase-check', () {
    final student = UserProfile(
      uid: 's1',
      fullName: 'Student One',
      email: 's1@univ.edu',
      role: UserRole.student,
      createdAt: DateTime(2026),
    );
    final teacher = UserProfile(
      uid: 't1',
      fullName: 'Teacher One',
      email: 't1@univ.edu',
      role: UserRole.teacher,
      createdAt: DateTime(2026),
    );

    test('allows signed-out, student, and teacher users', () {
      expect(
        resolveAppRedirect(user: null, location: '/firebase-check'),
        isNull,
      );
      expect(
        resolveAppRedirect(user: student, location: '/firebase-check'),
        isNull,
      );
      expect(
        resolveAppRedirect(user: teacher, location: '/firebase-check'),
        isNull,
      );
    });
  });
}

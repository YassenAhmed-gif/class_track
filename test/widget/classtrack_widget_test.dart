import 'package:class_track/core/services/firebase_providers.dart';
import 'package:class_track/core/services/location_service.dart';
import 'package:class_track/core/theme/app_theme.dart';
import 'package:class_track/core/widgets/circular_countdown.dart';
import 'package:class_track/core/widgets/status_banner.dart';
import 'package:class_track/data/models/attendance_session.dart';
import 'package:class_track/data/models/quiz_models.dart';
import 'package:class_track/features/attendance/view/punch_in_screen.dart';
import 'package:class_track/features/quiz/view/student_quiz_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import '../fakes/fake_repositories.dart';

void main() {
  group('class_track Mandatory Widget Tests', () {
    testWidgets(
      'Widget #1 & #2: Punch-in screen shows outside allowed area message and transitions to red rejected state',
      (tester) async {
        final sessionRepo = FakeSessionRepository();
        final attendanceRepo = FakeAttendanceRepository(
          sessionRepository: sessionRepo,
        );
        final session = await sessionRepo.createAttendanceSession(
          classId: 'c1',
          mode: AttendanceMode.locationPunchIn,
          teacherLatitude: 30.0444,
          teacherLongitude: 31.2357,
          allowedRadiusMeters: 25.0,
        );

        // ~111m away from instructor
        final farLocation = FakeLocationService(
          nextLocation: DeviceLocation(
            latitude: 30.0454,
            longitude: 31.2357,
            accuracyMeters: 6.0,
            isMocked: false,
            capturedAt: DateTime.now(),
          ),
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              sessionRepositoryProvider.overrideWithValue(sessionRepo),
              attendanceRepositoryProvider.overrideWithValue(attendanceRepo),
              locationServiceProvider.overrideWithValue(farLocation),
            ],
            child: ScreenUtilInit(
              designSize: const Size(390, 844),
              minTextAdapt: true,
              splitScreenMode: true,
              fontSizeResolver: AppTheme.clampedFontSize,
              builder: (_, _) => MaterialApp(
                theme: AppTheme.responsiveLightTheme,
                home: PunchInScreen(
                  sessionId: session.sessionId,
                  initialSession: session,
                ),
              ),
            ),
          ),
        );

        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        // Verify outside-allowed-area message is rendered
        expect(find.textContaining('Outside allowed area'), findsOneWidget);

        // Scroll to and press PUNCH IN button and verify rejected state + red AnimatedContainer
        final punchBtn = find.byKey(const Key('punch_in_submit_button'));
        await tester.ensureVisible(punchBtn);
        await tester.pump();
        await tester.tap(punchBtn);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));

        expect(find.text('Attendance Rejected'), findsOneWidget);
        expect(find.textContaining('Outside allowed area'), findsWidgets);

        final container = tester.widget<AnimatedContainer>(
          find.byKey(const Key('attendance_result_animated_container')),
        );
        final decoration = container.decoration as BoxDecoration;
        expect(decoration.color, equals(AppTheme.rejectedRedBg));
      },
    );

    testWidgets(
      'Widget #3: Quiz submission button remains disabled until all 5 questions are answered',
      (tester) async {
        final sessionRepo = FakeSessionRepository();
        final attendanceRepo = FakeAttendanceRepository(
          sessionRepository: sessionRepo,
        );

        final editableQuestions = List.generate(
          5,
          (i) => EditableQuizQuestion(
            id: 'q${i + 1}',
            prompt: 'Sample Quiz Question ${i + 1}',
            options: const ['Alpha', 'Beta', 'Gamma', 'Delta'],
            correctOptionIndex: 0,
          ),
        );

        final session = await sessionRepo.createAttendanceSession(
          classId: 'c1',
          mode: AttendanceMode.locationQuiz,
          teacherLatitude: 30.0444,
          teacherLongitude: 31.2357,
          allowedRadiusMeters: 25.0,
          quizTitle: 'Algorithms Quiz',
          quizQuestions: editableQuestions,
        );
        final publicQuiz = sessionRepo.quizzes[session.sessionId]!;

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              sessionRepositoryProvider.overrideWithValue(sessionRepo),
              attendanceRepositoryProvider.overrideWithValue(attendanceRepo),
              locationServiceProvider.overrideWithValue(FakeLocationService()),
            ],
            child: ScreenUtilInit(
              designSize: const Size(390, 844),
              minTextAdapt: true,
              splitScreenMode: true,
              fontSizeResolver: AppTheme.clampedFontSize,
              builder: (_, _) => MaterialApp(
                theme: AppTheme.responsiveLightTheme,
                home: StudentQuizScreen(
                  sessionId: session.sessionId,
                  initialSession: session,
                  initialQuiz: publicQuiz,
                ),
              ),
            ),
          ),
        );

        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        final submitFinder = find.byKey(const Key('submit_quiz_button'));
        await tester.scrollUntilVisible(submitFinder, 300);
        ElevatedButton submitBtn = tester.widget<ElevatedButton>(submitFinder);
        expect(submitBtn.onPressed, isNull);

        // Scroll back to top of quiz list, then answer questions 1..4
        await tester.scrollUntilVisible(
          find.byKey(const Key('student_q0_opt0')),
          -300,
        );
        for (var q = 0; q < 4; q++) {
          final optFinder = find.byKey(Key('student_q${q}_opt0'));
          await tester.scrollUntilVisible(optFinder, 200);
          await tester.tap(optFinder);
          await tester.pump();
        }
        await tester.scrollUntilVisible(submitFinder, 300);
        submitBtn = tester.widget<ElevatedButton>(submitFinder);
        expect(submitBtn.onPressed, isNull);

        // Answer 5th question -> button MUST become enabled
        final q5Opt = find.byKey(const Key('student_q4_opt0'));
        await tester.scrollUntilVisible(q5Opt, -200);
        await tester.tap(q5Opt);
        await tester.pump();

        await tester.scrollUntilVisible(submitFinder, 200);
        submitBtn = tester.widget<ElevatedButton>(submitFinder);
        expect(submitBtn.onPressed, isNotNull);

        // Submit quiz and confirm server-verified score 5/5 appears
        await tester.tap(submitFinder);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));

        expect(find.textContaining('Server-Verified Score: 5 / 5'), findsOneWidget);
      },
    );

    testWidgets(
      'Widget #4: Session countdown and active state transition cleanly on expiry',
      (tester) async {
        var expiredCalled = false;
        final fixedNow = DateTime(2026, 12, 18, 12, 0, 0);
        final expiry = fixedNow.add(const Duration(seconds: 2));

        await tester.pumpWidget(
          ScreenUtilInit(
            designSize: const Size(390, 844),
            minTextAdapt: true,
            splitScreenMode: true,
            fontSizeResolver: AppTheme.clampedFontSize,
            builder: (_, _) => MaterialApp(
              theme: AppTheme.responsiveLightTheme,
              home: StatefulBuilder(
                builder: (context, setState) {
                  return Scaffold(
                    body: Column(
                      children: [
                        SessionStatusBanner(
                          isActive: !expiredCalled,
                          modeLabel: 'Location Punch-In',
                          allowedRadiusMeters: 25,
                        ),
                        CircularSessionCountdown(
                          expiryTime: expiry,
                          totalDurationSeconds: 120,
                          nowProvider: () => fixedNow,
                          onExpired: () {
                            setState(() => expiredCalled = true);
                          },
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        );

        // Initially active
        expect(find.text('Session Active'), findsOneWidget);
        expect(find.byKey(const Key('countdown_timer_text')), findsOneWidget);

        // Advance past 2-second remaining duration
        await tester.pump(const Duration(seconds: 3));
        await tester.pumpAndSettle();

        expect(expiredCalled, isTrue);
        expect(find.text('Session Expired — Attendance Closed'), findsOneWidget);
        expect(find.text('00:00'), findsOneWidget);
      },
    );
  });
}

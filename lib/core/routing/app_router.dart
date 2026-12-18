import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../data/models/attendance_session.dart';
import '../../data/models/user_profile.dart';
import '../../features/attendance/view/punch_in_screen.dart';
import '../../features/attendance/view/start_session_screen.dart';
import '../../features/authentication/view/forgot_password_screen.dart';
import '../../features/authentication/view/login_screen.dart';
import '../../features/authentication/view/register_screen.dart';
import '../../features/classes/view/class_detail_screen.dart';
import '../../features/classes/view/student_home_screen.dart';
import '../../features/classes/view/teacher_home_screen.dart';
import '../../features/diagnostics/view/firebase_check_screen.dart';
import '../../features/profile/view/profile_screen.dart';
import '../../features/quiz/view/student_quiz_screen.dart';
import '../../features/teacher_dashboard/view/teacher_dashboard_screen.dart';
import '../services/firebase_providers.dart';

/// Pure redirect resolver extracted for easy unit testing of role-based
/// navigation and unauthorized route protection.
String? resolveAppRedirect({
  required UserProfile? user,
  required String location,
}) {
  if (location == '/firebase-check') {
    return null;
  }

  final isAuthRoute = location == '/login' ||
      location == '/register' ||
      location == '/forgot-password';

  if (user == null) {
    return isAuthRoute ? null : '/login';
  }

  final defaultHome = user.isTeacher ? '/teacher' : '/student';

  if (isAuthRoute || location == '/') {
    return defaultHome;
  }

  // Enforce strict role separation on protected routes.
  if (location.startsWith('/teacher') && !user.isTeacher) {
    return '/student';
  }
  if (location.endsWith('/start-session') && !user.isTeacher) {
    return '/student';
  }
  if (location.startsWith('/student') && user.isTeacher) {
    return '/teacher';
  }

  return null;
}

class _AuthRouterRefreshNotifier extends ChangeNotifier {
  void refresh() => notifyListeners();
}

final appRouterProvider = Provider<GoRouter>((ref) {
  final refreshNotifier = _AuthRouterRefreshNotifier();
  ref.listen<AsyncValue<UserProfile?>>(
    authStateProvider,
    (_, __) => refreshNotifier.refresh(),
  );

  final router = GoRouter(
    initialLocation: '/login',
    refreshListenable: refreshNotifier,
    redirect: (context, state) {
      final authAsync = ref.read(authStateProvider);
      if (authAsync.isLoading) return null;
      return resolveAppRedirect(
        user: authAsync.valueOrNull,
        location: state.matchedLocation,
      );
    },
    routes: [
      GoRoute(
        path: '/login',
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: '/register',
        builder: (context, state) => const RegisterScreen(),
      ),
      GoRoute(
        path: '/forgot-password',
        builder: (context, state) => const ForgotPasswordScreen(),
      ),
      GoRoute(
        path: '/firebase-check',
        builder: (context, state) => const FirebaseCheckScreen(),
      ),
      GoRoute(
        path: '/profile',
        builder: (context, state) => const ProfileScreen(),
      ),
      GoRoute(
        path: '/teacher',
        builder: (context, state) => const TeacherHomeScreen(),
      ),
      GoRoute(
        path: '/student',
        builder: (context, state) => const StudentHomeScreen(),
      ),
      GoRoute(
        path: '/class/:classId',
        builder: (context, state) => ClassDetailScreen(
          classId: state.pathParameters['classId']!,
        ),
      ),
      GoRoute(
        path: '/class/:classId/start-session',
        builder: (context, state) {
          final modeParam = state.uri.queryParameters['mode'];
          final initialMode = modeParam == AttendanceMode.locationQuiz.value
              ? AttendanceMode.locationQuiz
              : AttendanceMode.locationPunchIn;
          return StartSessionScreen(
            classId: state.pathParameters['classId']!,
            initialMode: initialMode,
          );
        },
      ),
      GoRoute(
        path: '/teacher/session/:sessionId',
        builder: (context, state) => TeacherDashboardScreen(
          sessionId: state.pathParameters['sessionId']!,
          classId: state.uri.queryParameters['classId'] ?? '',
        ),
      ),
      GoRoute(
        path: '/student/punch-in/:sessionId',
        builder: (context, state) => PunchInScreen(
          sessionId: state.pathParameters['sessionId']!,
        ),
      ),
      GoRoute(
        path: '/student/quiz/:sessionId',
        builder: (context, state) => StudentQuizScreen(
          sessionId: state.pathParameters['sessionId']!,
        ),
      ),
    ],
    errorBuilder: (context, state) => Scaffold(
      appBar: AppBar(title: const Text('Page Not Found')),
      body: Center(child: Text('Route not found: ${state.uri}')),
    ),
  );

  ref.onDispose(() {
    router.dispose();
    refreshNotifier.dispose();
  });

  return router;
});

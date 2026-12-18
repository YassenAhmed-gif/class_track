import 'package:class_track/core/routing/app_router.dart';
import 'package:class_track/core/utils/haversine.dart';
import 'package:class_track/core/utils/validators.dart';
import 'package:class_track/data/models/user_profile.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Haversine Distance & Radius Boundary', () {
    test('Unit #1: computes accurate Haversine distance in meters', () {
      final zeroDist = HaversineCalculator.distanceMeters(
        lat1: 30.0444,
        lon1: 31.2357,
        lat2: 30.0444,
        lon2: 31.2357,
      );
      expect(zeroDist, closeTo(0.0, 0.0001));

      // ~111.195 km per 1 degree latitude along a meridian
      final oneDegLat = HaversineCalculator.distanceMeters(
        lat1: 0.0,
        lon1: 0.0,
        lat2: 1.0,
        lon2: 0.0,
      );
      expect(oneDegLat, inInclusiveRange(111000.0, 111400.0));
    });

    test('Unit #2: accepts student inside and exactly on radius boundary (distance <= allowedRadius)', () {
      expect(
        HaversineCalculator.isWithinAllowedRadius(
          distanceMeters: 10.0,
          allowedRadiusMeters: 25.0,
        ),
        isTrue,
      );
      // Exact boundary condition MUST be accepted.
      expect(
        HaversineCalculator.isWithinAllowedRadius(
          distanceMeters: 25.0,
          allowedRadiusMeters: 25.0,
        ),
        isTrue,
      );
    });

    test('Unit #3: rejects student outside allowed radius', () {
      expect(
        HaversineCalculator.isWithinAllowedRadius(
          distanceMeters: 25.01,
          allowedRadiusMeters: 25.0,
        ),
        isFalse,
      );
      expect(
        HaversineCalculator.isWithinAllowedRadius(
          distanceMeters: 120.0,
          allowedRadiusMeters: 25.0,
        ),
        isFalse,
      );
    });

    test('rejects invalid WGS84 coordinates and Null Island (0, 0)', () {
      expect(
        HaversineCalculator.areValidCoordinates(latitude: 0, longitude: 0),
        isFalse,
      );
      expect(
        HaversineCalculator.areValidCoordinates(latitude: 95, longitude: 10),
        isFalse,
      );
      expect(
        HaversineCalculator.areValidCoordinates(latitude: 30.04, longitude: 31.23),
        isTrue,
      );
    });
  });

  group('Role-Based Navigation & Route Guards', () {
    final teacher = UserProfile(
      uid: 't1',
      fullName: 'Dr. Ada',
      email: 'ada@uni.edu',
      role: UserRole.teacher,
      createdAt: DateTime(2026),
    );
    final student = UserProfile(
      uid: 's1',
      fullName: 'Alan Student',
      email: 'alan@uni.edu',
      role: UserRole.student,
      createdAt: DateTime(2026),
    );

    test('redirects unauthenticated users away from protected routes to /login', () {
      expect(resolveAppRedirect(user: null, location: '/teacher'), '/login');
      expect(resolveAppRedirect(user: null, location: '/student'), '/login');
      expect(resolveAppRedirect(user: null, location: '/login'), isNull);
    });

    test('routes teacher and student to their role dashboards and blocks unauthorized cross-role routes', () {
      expect(resolveAppRedirect(user: teacher, location: '/login'), '/teacher');
      expect(resolveAppRedirect(user: student, location: '/login'), '/student');
      expect(resolveAppRedirect(user: student, location: '/teacher'), '/student');
      expect(
        resolveAppRedirect(user: student, location: '/class/c1/start-session'),
        '/student',
      );
      expect(
        resolveAppRedirect(user: teacher, location: '/student/punch-in/s1'),
        '/teacher',
      );
    });
  });

  group('Validators', () {
    test('validates email, password, join code, radius, and lecture title', () {
      expect(AppValidators.validateEmail('bad-email'), isNotNull);
      expect(AppValidators.validateEmail('student@uni.edu'), isNull);
      expect(AppValidators.validatePassword('short'), isNotNull);
      expect(AppValidators.validatePassword('StrongPass1!'), isNull);
      expect(AppValidators.validateJoinCode('AB'), isNotNull);
      expect(AppValidators.validateJoinCode('CS101A'), isNull);
      expect(AppValidators.validateRadius(2), isNotNull);
      expect(AppValidators.validateRadius(25), isNull);
      expect(AppValidators.validateLectureTitle(''), isNotNull);
      expect(AppValidators.validateLectureTitle('Intro to AI'), isNull);
      expect(AppValidators.validateClassDescription('A' * 501), isNotNull);
      expect(AppValidators.validateClassDescription('Algorithms'), isNull);
    });
  });
}

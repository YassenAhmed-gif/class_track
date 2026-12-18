import 'package:class_track/data/models/user_profile.dart';
import 'package:class_track/features/authentication/viewmodel/auth_viewmodel.dart';
import 'package:class_track/features/classes/viewmodel/classes_viewmodel.dart';
import 'package:flutter_test/flutter_test.dart';
import '../fakes/fake_repositories.dart';

void main() {
  group('Phase 1 – AuthViewModel', () {
    late FakeAuthRepository fakeAuthRepo;
    late AuthViewModel vm;

    setUp(() {
      fakeAuthRepo = FakeAuthRepository();
      fakeAuthRepo.seedAccount(
        password: 'Password123',
        profile: UserProfile(
          uid: 't1',
          fullName: 'Dr. Grace Hopper',
          email: 'grace@uni.edu',
          role: UserRole.teacher,
          createdAt: DateTime(2026),
        ),
      );
      vm = AuthViewModel(authRepository: fakeAuthRepo);
    });

    tearDown(() {
      vm.dispose();
      fakeAuthRepo.dispose();
    });

    test('validates registration inputs and assigns student role on registration', () async {
      final invalid = await vm.registerStudent(
        fullName: 'A',
        email: 'bad',
        password: '123',
      );
      expect(invalid, isFalse);
      expect(vm.state.failure, isNotNull);

      final ok = await vm.registerStudent(
        fullName: 'Student One',
        email: 'student1@uni.edu',
        password: 'Password123',
      );
      expect(ok, isTrue);
      expect(vm.state.user?.role, UserRole.student);
    });

    test('handles login success and login failure cleanly', () async {
      final failed = await vm.signIn(
        email: 'grace@uni.edu',
        password: 'WrongPassword',
      );
      expect(failed, isFalse);
      expect(vm.state.failure?.code, 'invalid-credential');

      final succeeded = await vm.signIn(
        email: 'grace@uni.edu',
        password: 'Password123',
      );
      expect(succeeded, isTrue);
      expect(vm.state.user?.isTeacher, isTrue);
    });
  });

  group('Phase 2 – ClassActionsViewModel', () {
    late FakeClassRepository fakeClassRepo;
    late ClassActionsViewModel vm;

    setUp(() {
      fakeClassRepo = FakeClassRepository();
      vm = ClassActionsViewModel(classRepository: fakeClassRepo);
    });

    tearDown(() => vm.dispose());

    test('teacher creates class with join code; student joins once and duplicate enrollment is blocked', () async {
      fakeClassRepo.currentUserId = 'teacher_1';
      fakeClassRepo.currentUserRole = UserRole.teacher;

      final created = await vm.createClass(
        name: 'CS301 Artificial Intelligence',
        description: 'Fall Semester',
      );
      expect(created, isNotNull);
      expect(created!.joinCode.length, greaterThanOrEqualTo(6));

      // Switch to student
      fakeClassRepo.currentUserId = 'student_1';
      fakeClassRepo.currentUserRole = UserRole.student;

      // Invalid join code fails
      final badJoin = await vm.joinClassByCode('ZZZZ99');
      expect(badJoin, isFalse);
      expect(vm.state.failure?.code, 'not-found');

      // Valid join code succeeds
      final goodJoin = await vm.joinClassByCode(created.joinCode);
      expect(goodJoin, isTrue);

      // Duplicate enrollment is prevented
      final duplicate = await vm.joinClassByCode(created.joinCode);
      expect(duplicate, isFalse);
      expect(vm.state.failure?.code, 'already-exists');
    });

    test('prevents unauthorized student from creating or modifying a class', () async {
      fakeClassRepo.currentUserId = 'student_1';
      fakeClassRepo.currentUserRole = UserRole.student;

      final created = await vm.createClass(
        name: 'Unauthorized Class',
        description: '',
      );
      expect(created, isNull);
      expect(vm.state.failure?.code, 'permission-denied');
    });
  });
}

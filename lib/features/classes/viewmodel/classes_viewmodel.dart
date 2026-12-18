import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/errors/app_failure.dart';
import '../../../core/services/firebase_providers.dart';
import '../../../core/utils/validators.dart';
import '../../../data/models/attendance_session.dart';
import '../../../data/models/class_model.dart';
import '../../../data/models/enrollment_model.dart';
import '../../../data/repositories/class_repository.dart';

final teacherClassesProvider =
    StreamProvider.family<List<ClassModel>, String>((ref, teacherId) {
  return ref.watch(classRepositoryProvider).watchTeacherClasses(teacherId);
});

final studentClassesProvider =
    StreamProvider.family<List<ClassModel>, String>((ref, studentId) {
  return ref.watch(classRepositoryProvider).watchStudentClasses(studentId);
});

final classDetailProvider =
    StreamProvider.family<ClassModel?, String>((ref, classId) {
  return ref.watch(classRepositoryProvider).watchClassById(classId);
});

final classEnrollmentsProvider =
    StreamProvider.family<List<EnrollmentModel>, String>((ref, classId) {
  return ref.watch(classRepositoryProvider).watchClassEnrollments(classId);
});

final classSessionsProvider =
    StreamProvider.family<List<AttendanceSession>, String>((ref, classId) {
  return ref.watch(sessionRepositoryProvider).watchClassSessions(classId);
});

class ClassActionState extends Equatable {
  const ClassActionState({
    this.isLoading = false,
    this.failure,
    this.successMessage,
    this.lastCreatedClass,
  });

  final bool isLoading;
  final AppFailure? failure;
  final String? successMessage;
  final ClassModel? lastCreatedClass;

  ClassActionState copyWith({
    bool? isLoading,
    AppFailure? failure,
    bool clearFailure = false,
    String? successMessage,
    bool clearSuccess = false,
    ClassModel? lastCreatedClass,
  }) {
    return ClassActionState(
      isLoading: isLoading ?? this.isLoading,
      failure: clearFailure ? null : (failure ?? this.failure),
      successMessage:
          clearSuccess ? null : (successMessage ?? this.successMessage),
      lastCreatedClass: lastCreatedClass ?? this.lastCreatedClass,
    );
  }

  @override
  List<Object?> get props => [
        isLoading,
        failure,
        successMessage,
        lastCreatedClass,
      ];
}

class ClassActionsViewModel extends StateNotifier<ClassActionState> {
  ClassActionsViewModel({required ClassRepository classRepository})
      : _classRepository = classRepository,
        super(const ClassActionState());

  final ClassRepository _classRepository;

  void clearMessages() {
    state = state.copyWith(clearFailure: true, clearSuccess: true);
  }

  Future<ClassModel?> createClass({
    required String name,
    required String description,
  }) async {
    final nameError = AppValidators.validateClassName(name);
    if (nameError != null) {
      state = state.copyWith(
        failure: AppFailure(code: 'invalid-class-name', message: nameError),
        clearSuccess: true,
      );
      return null;
    }
    final descError = AppValidators.validateClassDescription(description);
    if (descError != null) {
      state = state.copyWith(
        failure: AppFailure(code: 'invalid-class-description', message: descError),
        clearSuccess: true,
      );
      return null;
    }

    state = state.copyWith(
      isLoading: true,
      clearFailure: true,
      clearSuccess: true,
    );

    try {
      final created = await _classRepository.createClass(
        name: name.trim(),
        description: description.trim(),
      );
      state = state.copyWith(
        isLoading: false,
        lastCreatedClass: created,
        successMessage:
            'Class "${created.name}" created with join code ${created.joinCode}.',
      );
      return created;
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        failure: AppFailure.fromObject(e),
      );
      return null;
    }
  }

  Future<bool> updateClass(ClassModel updatedClass) async {
    final nameError = AppValidators.validateClassName(updatedClass.name);
    if (nameError != null) {
      state = state.copyWith(
        failure: AppFailure(code: 'invalid-class-name', message: nameError),
        clearSuccess: true,
      );
      return false;
    }
    final descError =
        AppValidators.validateClassDescription(updatedClass.description);
    if (descError != null) {
      state = state.copyWith(
        failure: AppFailure(
          code: 'invalid-class-description',
          message: descError,
        ),
        clearSuccess: true,
      );
      return false;
    }

    state = state.copyWith(
      isLoading: true,
      clearFailure: true,
      clearSuccess: true,
    );

    try {
      await _classRepository.updateClass(classModel: updatedClass);
      state = state.copyWith(
        isLoading: false,
        successMessage: 'Class details updated.',
      );
      return true;
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        failure: AppFailure.fromObject(e),
      );
      return false;
    }
  }

  Future<bool> joinClassByCode(String rawCode) async {
    final codeError = AppValidators.validateJoinCode(rawCode);
    if (codeError != null) {
      state = state.copyWith(
        failure: AppFailure(code: 'invalid-join-code', message: codeError),
        clearSuccess: true,
      );
      return false;
    }

    state = state.copyWith(
      isLoading: true,
      clearFailure: true,
      clearSuccess: true,
    );

    try {
      await _classRepository.joinClassByCode(
        joinCode: rawCode.trim().toUpperCase(),
      );
      state = state.copyWith(
        isLoading: false,
        successMessage: 'Successfully enrolled in class!',
      );
      return true;
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        failure: AppFailure.fromObject(e),
      );
      return false;
    }
  }
}

final classActionsViewModelProvider =
    StateNotifierProvider<ClassActionsViewModel, ClassActionState>(
  (ref) => ClassActionsViewModel(
    classRepository: ref.watch(classRepositoryProvider),
  ),
);

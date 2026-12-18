import '../models/class_model.dart';
import '../models/enrollment_model.dart';

abstract class ClassRepository {
  Stream<List<ClassModel>> watchTeacherClasses(String teacherId);

  Stream<List<ClassModel>> watchStudentClasses(String studentId);

  Stream<ClassModel?> watchClassById(String classId);

  Stream<List<EnrollmentModel>> watchClassEnrollments(String classId);

  Future<ClassModel> createClass({
    required String name,
    required String description,
  });

  Future<void> updateClass({
    required ClassModel classModel,
  });

  Future<EnrollmentModel> joinClassByCode({
    required String joinCode,
  });
}

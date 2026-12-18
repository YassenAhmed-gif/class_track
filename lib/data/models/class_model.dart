import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:equatable/equatable.dart';
import 'user_profile.dart';

class ClassModel extends Equatable {
  const ClassModel({
    required this.classId,
    required this.name,
    required this.description,
    required this.teacherId,
    required this.joinCode,
    required this.createdAt,
    required this.isActive,
  });

  final String classId;
  final String name;
  final String description;
  final String teacherId;
  final String joinCode;
  final DateTime createdAt;
  final bool isActive;

  factory ClassModel.fromMap(Map<String, dynamic> map, {String? id}) {
    return ClassModel(
      classId: map['classId'] as String? ?? id ?? '',
      name: map['name'] as String? ?? '',
      description: map['description'] as String? ?? '',
      teacherId: map['teacherId'] as String? ?? '',
      joinCode: map['joinCode'] as String? ?? '',
      createdAt: parseFirestoreDateTime(
        map['createdAt'] ?? map['createdAtMillis'],
      ),
      isActive: map['isActive'] as bool? ?? true,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'classId': classId,
      'name': name,
      'description': description,
      'teacherId': teacherId,
      'joinCode': joinCode,
      'createdAt': Timestamp.fromDate(createdAt),
      'isActive': isActive,
    };
  }

  ClassModel copyWith({
    String? name,
    String? description,
    bool? isActive,
  }) {
    return ClassModel(
      classId: classId,
      name: name ?? this.name,
      description: description ?? this.description,
      teacherId: teacherId,
      joinCode: joinCode,
      createdAt: createdAt,
      isActive: isActive ?? this.isActive,
    );
  }

  @override
  List<Object?> get props => [
        classId,
        name,
        description,
        teacherId,
        joinCode,
        createdAt,
        isActive,
      ];
}

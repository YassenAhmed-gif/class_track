import 'package:equatable/equatable.dart';
import '../models/quiz_models.dart';

class AiQuizGenerationResult extends Equatable {
  const AiQuizGenerationResult({
    required this.lectureTitle,
    required this.questions,
    required this.latencyMs,
    required this.model,
  });

  final String lectureTitle;
  final List<EditableQuizQuestion> questions;
  final int latencyMs;
  final String model;

  @override
  List<Object?> get props => [lectureTitle, questions, latencyMs, model];
}

abstract class AiQuizRepository {
  Future<AiQuizGenerationResult> generateQuiz({
    required String lectureTitle,
  });
}

import 'package:equatable/equatable.dart';
import 'user_profile.dart';

/// Public quiz question visible to students. NEVER contains correctOptionIndex.
class PublicQuizQuestion extends Equatable {
  const PublicQuizQuestion({
    required this.id,
    required this.prompt,
    required this.options,
  });

  final String id;
  final String prompt;
  final List<String> options;

  factory PublicQuizQuestion.fromMap(Map<String, dynamic> map) {
    final rawOptions = (map['options'] as List<dynamic>? ?? const [])
        .map((e) => e.toString())
        .toList();
    return PublicQuizQuestion(
      id: map['id'] as String? ?? '',
      prompt: map['prompt'] as String? ?? '',
      options: rawOptions,
    );
  }

  @override
  List<Object?> get props => [id, prompt, options];
}

class PublicQuiz extends Equatable {
  const PublicQuiz({
    required this.quizId,
    required this.sessionId,
    required this.classId,
    required this.teacherId,
    required this.title,
    required this.questions,
    required this.createdAt,
  });

  final String quizId;
  final String sessionId;
  final String classId;
  final String teacherId;
  final String title;
  final List<PublicQuizQuestion> questions;
  final DateTime createdAt;

  factory PublicQuiz.fromMap(Map<String, dynamic> map, {String? id}) {
    final rawQuestions = (map['questions'] as List<dynamic>? ?? const [])
        .whereType<Map>()
        .map((e) => PublicQuizQuestion.fromMap(Map<String, dynamic>.from(e)))
        .toList();
    return PublicQuiz(
      quizId: map['quizId'] as String? ?? id ?? '',
      sessionId: map['sessionId'] as String? ?? id ?? '',
      classId: map['classId'] as String? ?? '',
      teacherId: map['teacherId'] as String? ?? '',
      title: map['title'] as String? ?? '',
      questions: rawQuestions,
      createdAt: parseFirestoreDateTime(map['createdAt']),
    );
  }

  @override
  List<Object?> get props => [
        quizId,
        sessionId,
        classId,
        teacherId,
        title,
        questions,
        createdAt,
      ];
}

/// Teacher-only editable question model (used in Quiz Builder and AI Quiz Review).
class EditableQuizQuestion extends Equatable {
  const EditableQuizQuestion({
    required this.id,
    required this.prompt,
    required this.options,
    required this.correctOptionIndex,
    this.explanation = '',
  });

  final String id;
  final String prompt;
  final List<String> options;
  final int correctOptionIndex;
  final String explanation;

  factory EditableQuizQuestion.empty(int index) {
    return EditableQuizQuestion(
      id: 'q${index + 1}',
      prompt: '',
      options: const ['', '', '', ''],
      correctOptionIndex: 0,
      explanation: '',
    );
  }

  factory EditableQuizQuestion.fromMap(Map<String, dynamic> map, int index) {
    final opts = (map['options'] as List<dynamic>? ?? const [])
        .map((e) => e.toString())
        .toList();
    while (opts.length < 4) {
      opts.add('');
    }
    final rawCorrect = (map['correctOptionIndex'] as num?)?.toInt() ?? 0;
    return EditableQuizQuestion(
      id: (map['id'] as String?)?.isNotEmpty == true
          ? map['id'] as String
          : 'q${index + 1}',
      prompt: map['prompt'] as String? ?? '',
      options: opts.take(4).toList(),
      correctOptionIndex: rawCorrect.clamp(0, 3),
      explanation: map['explanation'] as String? ?? '',
    );
  }

  Map<String, dynamic> toPayload() {
    return {
      'id': id,
      'prompt': prompt.trim(),
      'options': options.map((e) => e.trim()).toList(),
      'correctOptionIndex': correctOptionIndex,
      'explanation': explanation.trim(),
    };
  }

  bool get isValid {
    final trimmedPrompt = prompt.trim();
    if (trimmedPrompt.length < 5 || trimmedPrompt.length > 500) return false;
    if (options.length != 4) return false;
    final trimmed = options.map((o) => o.trim()).toList();
    if (trimmed.any((o) => o.isEmpty || o.length > 250)) return false;
    final distinct = trimmed.map((o) => o.toLowerCase()).toSet();
    if (distinct.length != 4) return false;
    return correctOptionIndex >= 0 && correctOptionIndex < 4;
  }

  EditableQuizQuestion copyWith({
    String? prompt,
    List<String>? options,
    int? correctOptionIndex,
    String? explanation,
  }) {
    return EditableQuizQuestion(
      id: id,
      prompt: prompt ?? this.prompt,
      options: options ?? this.options,
      correctOptionIndex: correctOptionIndex ?? this.correctOptionIndex,
      explanation: explanation ?? this.explanation,
    );
  }

  @override
  List<Object?> get props => [
        id,
        prompt,
        options,
        correctOptionIndex,
        explanation,
      ];
}

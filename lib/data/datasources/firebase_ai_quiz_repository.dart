import 'dart:convert';
import 'package:firebase_ai/firebase_ai.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../core/constants/app_constants.dart';
import '../../core/exceptions/app_exception.dart';
import '../models/quiz_models.dart';
import '../repositories/ai_quiz_repository.dart';

class FirebaseAiQuizRepository implements AiQuizRepository {
  FirebaseAiQuizRepository({
    FirebaseAuth? auth,
    String geminiModel = defaultGeminiModel,
    GenerativeModel? model,
  })  : _auth = auth,
        _geminiModel = geminiModel,
        _modelOverride = model;

  final FirebaseAuth? _auth;
  final String _geminiModel;
  final GenerativeModel? _modelOverride;

  static const String localFallbackModel = 'local-draft-fallback';
  static const String defaultGeminiModel = String.fromEnvironment(
    'GEMINI_MODEL',
    defaultValue: 'gemini-2.5-flash',
  );

  static final Schema _quizResponseSchema = Schema.array(
    description: 'Exactly 5 university-level multiple-choice questions.',
    items: Schema.object(
      properties: {
        'prompt': Schema.string(
          description: 'Clear question text between 10 and 200 characters.',
        ),
        'options': Schema.array(
          description: 'Exactly 4 distinct plausible answer choices.',
          items: Schema.string(),
        ),
        'correctOptionIndex': Schema.integer(
          description: 'Zero-based index (0, 1, 2, or 3) of the correct option.',
        ),
        'explanation': Schema.string(
          description: 'Concise 1-sentence explanation of the correct answer.',
        ),
      },
    ),
  );

  GenerativeModel _resolveModel() {
    if (_modelOverride != null) return _modelOverride;
    return FirebaseAI.googleAI(auth: _auth).generativeModel(
      model: _geminiModel,
      generationConfig: GenerationConfig(
        temperature: 0.4,
        responseMimeType: 'application/json',
        responseSchema: _quizResponseSchema,
      ),
    );
  }

  /// Parses and validates raw JSON text returned by Gemini into exactly
  /// 5 valid [EditableQuizQuestion] entries.
  static List<EditableQuizQuestion> parseQuizJsonText(String rawText) {
    if (rawText.trim().isEmpty) {
      throw const AppException(
        code: 'invalid-ai-output',
        message: 'Firebase AI returned empty question text.',
      );
    }

    var jsonText = rawText.trim();
    if (jsonText.startsWith('```')) {
      jsonText = jsonText
          .replaceFirst(RegExp(r'^```(?:json)?\s*', caseSensitive: false), '')
          .replaceFirst(RegExp(r'\s*```$'), '')
          .trim();
    }

    final parsedQuestions = jsonDecode(jsonText);
    if (parsedQuestions is! List ||
        parsedQuestions.length != AppConstants.requiredQuizQuestions) {
      throw const AppException(
        code: 'invalid-ai-output',
        message: 'Firebase AI did not return exactly 5 quiz questions.',
      );
    }

    final questions = <EditableQuizQuestion>[];
    for (var i = 0; i < parsedQuestions.length; i++) {
      final item = parsedQuestions[i];
      if (item is! Map) {
        throw AppException(
          code: 'invalid-ai-output',
          message: 'Question ${i + 1} from Firebase AI is malformed.',
        );
      }
      final q = EditableQuizQuestion.fromMap(
        Map<String, dynamic>.from(item),
        i,
      );
      if (!q.isValid) {
        throw AppException(
          code: 'invalid-ai-output',
          message:
              'Question ${i + 1} from Firebase AI failed validation (needs 4 distinct options and a valid prompt).',
        );
      }
      questions.add(q);
    }
    return questions;
  }

  /// Parses a REST `generateContent` JSON envelope into 5 validated questions.
  static List<EditableQuizQuestion> parseGeminiResponseBody(String body) {
    final decoded = jsonDecode(body);
    if (decoded is! Map) {
      throw const AppException(
        code: 'invalid-ai-output',
        message: 'Unexpected response format from Gemini API.',
      );
    }

    final candidates = decoded['candidates'];
    if (candidates is! List || candidates.isEmpty) {
      throw const AppException(
        code: 'invalid-ai-output',
        message: 'Gemini API returned no quiz candidates.',
      );
    }

    final firstCandidate = candidates.first;
    final content = firstCandidate is Map ? firstCandidate['content'] : null;
    final parts = content is Map ? content['parts'] : null;
    String? rawText;
    if (parts is List && parts.isNotEmpty) {
      final firstPart = parts.first;
      if (firstPart is Map) {
        rawText = firstPart['text']?.toString();
      }
    }

    return parseQuizJsonText(rawText ?? '');
  }

  /// Builds 5 editable starter questions locally (for offline/demo use).
  static AiQuizGenerationResult buildLocalDraftQuiz(String lectureTitle) {
    final topic = lectureTitle.trim();
    final questions = <EditableQuizQuestion>[
      EditableQuizQuestion(
        id: 'q1',
        prompt: 'What is the primary goal covered in "$topic"?',
        options: [
          'Understanding the core concepts of $topic',
          'Replacing unrelated coursework requirements',
          'Ignoring foundational terminology and examples',
          'Skipping practical problem-solving exercises',
        ],
        correctOptionIndex: 0,
        explanation:
            'Starter draft — edit this question and options to match your lecture slides.',
      ),
      EditableQuizQuestion(
        id: 'q2',
        prompt: 'Which approach best helps verify mastery of "$topic"?',
        options: [
          'Memorizing headings without practicing examples',
          'Applying $topic concepts to solve structured problems',
          'Reviewing only the final conclusion slide',
          'Avoiding feedback on practice questions',
        ],
        correctOptionIndex: 1,
        explanation:
            'Starter draft — replace with a concept check specific to your lecture.',
      ),
      EditableQuizQuestion(
        id: 'q3',
        prompt:
            'When working on an assignment about "$topic", what should you check first?',
        options: [
          'Random unrelated formulas from another subject',
          'Color formatting of the document header',
          'The definitions, assumptions, and constraints of $topic',
          'Unverified notes without citing the lecture',
        ],
        correctOptionIndex: 2,
        explanation:
            'Starter draft — customize with a real scenario or calculation from class.',
      ),
      EditableQuizQuestion(
        id: 'q4',
        prompt:
            'Which statement accurately describes a common mistake in "$topic"?',
        options: [
          'Checking boundary conditions before concluding',
          'Cross-checking results with worked lecture examples',
          'Documenting each step of the reasoning clearly',
          'Applying a rule from $topic without verifying its preconditions',
        ],
        correctOptionIndex: 3,
        explanation:
            'Starter draft — swap in a common misconception students should avoid.',
      ),
      EditableQuizQuestion(
        id: 'q5',
        prompt:
            'How does "$topic" typically connect to future course modules?',
        options: [
          'It provides prerequisite concepts used in later lectures',
          'It has no connection to any other topic in the course',
          'It only applies to administrative syllabus setup',
          'It removes the need to review previous fundamentals',
        ],
        correctOptionIndex: 0,
        explanation:
            'Starter draft — update to reference your upcoming lecture or lab.',
      ),
    ];

    return AiQuizGenerationResult(
      lectureTitle: topic,
      questions: questions,
      latencyMs: 0,
      model: localFallbackModel,
    );
  }

  /// Friendly error message for common Firebase AI Logic setup failures.
  static AppException mapFirebaseAiError(Object error) {
    final msg = error.toString();
    final lower = msg.toLowerCase();
    if (lower.contains('api has not been used') ||
        lower.contains('not been enabled') ||
        lower.contains('firebaseai') && lower.contains('disabled') ||
        lower.contains('permission_denied') ||
        lower.contains('403')) {
      return AppException(
        code: 'firebase-ai-not-enabled',
        message:
            'Firebase AI Logic is not enabled or denied for this project yet. '
            'Open Firebase Console → classtrack-2962a → AI Logic → Get started → '
            'select "Gemini Developer API". Details: $msg',
        cause: error,
      );
    }
    return AppException(
      code: 'firebase-ai-error',
      message: 'Firebase AI error: $msg',
      cause: error,
    );
  }

  @override
  Future<AiQuizGenerationResult> generateQuiz({
    required String lectureTitle,
  }) async {
    final trimmed = lectureTitle.trim();
    final sw = Stopwatch()..start();

    final promptText = [
      'Create exactly 5 university-level multiple-choice questions for a lecture titled: "$trimmed".',
      'Each question must:',
      '- Test genuine conceptual understanding of the topic.',
      '- Have a clear prompt between 10 and 200 characters.',
      '- Have exactly 4 distinct, plausible answer options (each under 150 characters).',
      '- Specify correctOptionIndex (0, 1, 2, or 3).',
      '- Include a concise 1-sentence explanation.',
      'Vary the correctOptionIndex across the 5 questions.',
    ].join('\n');

    try {
      final model = _resolveModel();
      final response = await model
          .generateContent([Content.text(promptText)])
          .timeout(const Duration(seconds: 35));
      sw.stop();

      final questions = parseQuizJsonText(response.text ?? '');
      return AiQuizGenerationResult(
        lectureTitle: trimmed,
        questions: questions,
        latencyMs: sw.elapsedMilliseconds,
        model: _geminiModel,
      );
    } on AppException {
      rethrow;
    } catch (e) {
      throw mapFirebaseAiError(e);
    }
  }
}

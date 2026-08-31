import 'dart:convert';

class QuizQuestion {
  const QuizQuestion({
    this.id,
    required this.topic,
    required this.difficulty,
    required this.question,
    required this.choices,
    required this.correctIndex,
    required this.explanation,
    this.used = false,
    required this.createdAt,
  });

  final int? id;
  final String topic;
  final String difficulty;
  final String question;
  final List<String> choices;
  final int correctIndex;
  final String explanation;
  final bool used;
  final int createdAt;

  factory QuizQuestion.fromMap(Map<String, Object?> map) => QuizQuestion(
        id: map['id'] as int?,
        topic: map['topic'] as String,
        difficulty: map['difficulty'] as String,
        question: map['question'] as String,
        choices:
            (jsonDecode(map['choices_json'] as String) as List).cast<String>(),
        correctIndex: map['correct_index'] as int,
        explanation: map['explanation'] as String,
        used: (map['used'] as int? ?? 0) == 1,
        createdAt: map['created_at'] as int,
      );

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'topic': topic,
        'difficulty': difficulty,
        'question': question,
        'choices_json': jsonEncode(choices),
        'correct_index': correctIndex,
        'explanation': explanation,
        'used': used ? 1 : 0,
        'created_at': createdAt,
      };

  factory QuizQuestion.fromApiJson(Map<String, dynamic> json) => QuizQuestion(
        topic: normalizeTopicName(json['topic'] as String),
        difficulty: json['difficulty'] as String? ?? 'beginner',
        question: json['question'] as String,
        choices: (json['choices'] as List).cast<String>(),
        correctIndex: json['correct_answer_index'] as int,
        explanation: json['explanation'] as String,
        createdAt: DateTime.now().millisecondsSinceEpoch,
      );
}

class TopicSelection {
  const TopicSelection({required this.name, required this.difficulty});

  final String name;
  final String difficulty;

  Map<String, dynamic> toJson() => {'name': name, 'difficulty': difficulty};
}

/// Normalizes topic for storage/display — strips trailing difficulty suffix
/// like " (beginner)" that the AI sometimes appends despite "verbatim" prompt,
/// which otherwise creates duplicate groups: "Programming" vs "Programming (beginner)".
String normalizeTopicName(String raw) {
  final t = raw.trim();
  // Remove trailing " (beginner|intermediate|advanced)" case-insensitive
  final m = RegExp(r'\s*\((beginner|intermediate|advanced)\)\s*$', caseSensitive: false).firstMatch(t);
  if (m != null) return t.substring(0, m.start).trim();
  return t;
}



class TopicCategory {
  const TopicCategory({required this.name, required this.topics});

  final String name;
  final List<String> topics;
}

const topicCatalog = <TopicCategory>[
  TopicCategory(name: 'Study & Focus', topics: ['Focus', 'Deep Work', 'Memory', 'Speed Reading']),
  TopicCategory(name: 'Science', topics: ['Physics', 'Chemistry', 'Biology', 'Astronomy']),
  TopicCategory(name: 'Humanities', topics: ['History', 'Geography', 'Philosophy', 'Literature']),
  TopicCategory(name: 'Tech', topics: ['Programming', 'AI & ML', 'Cybersecurity', 'Databases']),
  TopicCategory(name: 'Math', topics: ['Algebra', 'Geometry', 'Calculus', 'Statistics']),
  TopicCategory(name: 'Languages', topics: ['English', 'Spanish', 'French', 'German']),
  TopicCategory(name: 'Life Skills', topics: ['Personal Finance', 'Productivity', 'Nutrition', 'Psychology']),
];

const difficultyLevels = <String>['beginner', 'intermediate', 'advanced'];

String difficultyLabel(String difficulty) => switch (difficulty) {
      'intermediate' => 'Intermediate',
      'advanced' => 'Advanced',
      _ => 'Beginner',
    };

bool isValidTopicSelection(int count) => count >= 2 && count <= 5;

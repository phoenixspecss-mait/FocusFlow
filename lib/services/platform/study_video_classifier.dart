import 'dart:math' as math;

/// Small, locally trained multinomial Naive Bayes classifier.
///
/// Training examples are synthetic metadata snippets. They describe how
/// instructional and non-instructional videos are presented across subjects,
/// rather than listing subjects the feed is allowed to return.
class StudyVideoClassifier {
  StudyVideoClassifier._() : _weights = _train();

  static final shared = StudyVideoClassifier._();

  final Map<String, double> _weights;
  static final _word = RegExp(r'[\p{L}\p{M}\p{N}]+', unicode: true);

  double score({
    required String title,
    required String description,
    required Iterable<String> tags,
    required bool educationCategory,
  }) {
    // Category is supporting evidence. A strong explanation can pass without it.
    return -0.55 +
        (educationCategory ? 0.7 : 0.0) +
        1.2 * _evidence(title, limit: 32, cap: 4) +
        _evidence(description, limit: 100, cap: 3.4) +
        0.32 * _evidence(tags.take(20).join(' '), limit: 45, cap: 2);
  }

  double _evidence(String value, {required int limit, required double cap}) {
    // Repeating a word in hashtags or a copied description adds no evidence.
    var evidence = 0.0;
    for (final token in _tokens(value).take(limit).toSet()) {
      evidence += _weights[token] ?? 0;
    }
    return evidence.clamp(-cap, cap);
  }

  static Iterable<String> _tokens(String text) => _word
      .allMatches(text.toLowerCase())
      .map((match) => match[0]!)
      .where((token) => token.length >= 3 && !_stopWords.contains(token));

  static Map<String, double> _train() {
    final study = <String, int>{};
    final other = <String, int>{};

    void count(List<String> examples, Map<String, int> totals) {
      for (final example in examples) {
        for (final token in _tokens(example).toSet()) {
          totals.update(token, (previous) => previous + 1, ifAbsent: () => 1);
        }
      }
    }

    count(_instructional, study);
    count(_nonInstructional, other);
    final vocabulary = {...study.keys, ...other.keys};
    final studyTotal =
        study.values.fold(0, (a, b) => a + b) + vocabulary.length;
    final otherTotal =
        other.values.fold(0, (a, b) => a + b) + vocabulary.length;
    return {
      for (final word in vocabulary)
        word: math.log(
          ((study[word] ?? 0) + 1) /
              studyTotal /
              (((other[word] ?? 0) + 1) / otherTotal),
        ),
    };
  }

  static const _stopWords = {
    'and',
    'are',
    'can',
    'for',
    'from',
    'has',
    'have',
    'her',
    'his',
    'into',
    'our',
    'the',
    'their',
    'then',
    'this',
    'that',
    'was',
    'were',
    'with',
    'you',
    'your',
    'www',
    'http',
    'https',
    'com',
    'youtube',
    'video',
  };

  static const _instructional = [
    'A classroom lecture connects definitions to worked examples and practice problems.',
    'Recorded university lecture with a review of the previous reading and a question session.',
    'We break down each concept and explain why the reasoning works.',
    'Watch a worked example, derive the formula, and check your reasoning.',
    'An introductory lesson on comparing graphs and interpreting the results.',
    'An annotated reading of an archival source with context and analysis.',
    'What the author means here: a close reading of the poem and its imagery.',
    'A guided analysis of museum objects, their materials and historical context.',
    'Learn how the proof works by following the diagram and each derivation.',
    'An instructor demonstrates each step, with a diagram and a practical exercise.',
    'Follow the walkthrough to build a working example and debug common mistakes.',
    'A beginner tutorial with exercises, explanations and a worked solution.',
    'The instructor walks through a case study and explains the trade-offs.',
    'A demonstration of the measurement followed by interpretation of the evidence.',
    'Exam revision: practice questions, worked solutions and common mistakes.',
    'A mini course covering foundational concepts, vocabulary and examples.',
    'The seminar compares competing interpretations and discusses their evidence.',
    'We compare the arguments in a primary source and show how the interpretation changes.',
    'An annotated example of how to apply the method, including common pitfalls.',
    'A practice exercise with sample pronunciations, translations and usage.',
    'Examples and analysis of sentence structure and how to use it in conversation.',
    'An overview of the theory with classroom examples and a reading guide.',
    'An interactive lesson with a diagram, explanations, and a walkthrough.',
    'Research explained: we interpret the observations and walk through the evidence.',
    'How to solve the problem step by step: a tutorial with practice problems.',
    'A live demonstration is followed by a clear explanation of the technique.',
    'What makes the system behave this way? The explanation compares two cases and analyzes the results.',
    'Clase explicada paso a paso con ejemplos, ejercicios prácticos y soluciones.',
    'Explicación del concepto y análisis de un ejemplo con ejercicios.',
    'Cours expliqué pas à pas avec des exemples, exercices et solutions.',
    'Analyse de sources avec des exemples et une explication de la méthode.',
    'Vorlesung mit Beispielen, Erklärung, Übungen und Lösungen.',
    'Beispiele und Übungen mit einer Erklärung der Methode.',
    'उदाहरण अभ्यास समाधान और सिद्धांत की व्याख्या कक्षा पाठ।',
    'समझिए उदाहरण और प्रश्न समाधान चरणबद्ध व्याख्या।',
  ];

  static const _nonInstructional = [
    'Epic gameplay compilation and streamer reactions with funny highlights.',
    'An entertainment compilation of unbelievable clips, memes and viral moments.',
    'Watch my reaction to a famous creator and the drama that followed.',
    'Movie trailer, soundtrack and behind the scenes celebrity gossip.',
    'Daily vlog about what I ate, shopping, a house tour and my weekend.',
    'This motivational speech will change your life. Believe in yourself and never quit.',
    'The ultimate discipline mindset motivation edit with inspirational quotes.',
    'A motivation tutorial with affirmations and speeches to unlock a successful mindset.',
    'Motivation compilation with gym clips, inspiring speeches and productivity hype.',
    'Procrastination motivation speech, affirmations and an inspirational montage.',
    'Celebrity interview reaction, gossip, drama and trending clips.',
    'Unboxing and shopping haul with affiliate discount codes and giveaways.',
    'Watch the sports highlights, best goals and funny fan reactions.',
    'A relaxing compilation of ambient footage and music playing in the background.',
    'A meme compilation of the funniest pranks and reactions this week.',
    'Movie recap and viral trailer reaction with cinematic soundtrack.',
    'A day in my life, a vlog and montage with no instruction.',
    'Study motivation compilation with a motivational soundtrack and influencer speeches.',
    'Space footage compilation and cinematic clips with dramatic music.',
    'A viral entertainment clip, reaction and comedy sketch.',
    'Sit back and enjoy this gameplay series, challenges and stream highlights.',
    'My personal motivational journey with a pep talk, discipline speech and inspirational quotes.',
    "There's a surprise giveaway at the end of this unboxing vlog.",
    'All the best moments mashed into one compilation of clips, edits and highlights.',
    'A trending dance music video with celebrity cameos and a funny prank.',
    'Vlog de compras, recopilación de memes y reacciones divertidas.',
    'Discurso motivacional con frases de éxito y montaje inspirador.',
    'Compilation de clips drôles, réactions, blagues et extraits viraux.',
    'Discours de motivation et montage avec musique inspirante.',
    'Lustige Reaktionen, Gaming Highlights und ein Shopping Vlog.',
    'Motivationsrede, inspirierende Zitate und Musik im Hintergrund.',
    'मजेदार वीडियो वायरल क्लिप फिल्मी गाने और रिएक्शन।',
    'मोटिवेशन भाषण सफलता प्रेरणादायक वीडियो और म्यूजिक।',
  ];
}

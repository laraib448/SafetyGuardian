/// Lightweight keyword-based classifier that scores an incident report's
/// urgency, implementing the proposal's "AI-Powered Report Prioritization"
/// module ("keyword-based NLP analysis... classifies reports into High,
/// Medium, or Low priority"). Runs instantly and fully on-device — no model
/// download or network call needed.
class PriorityClassifier {
  static const List<String> _highCategories = [
    'Murder',
    'Robbery',
    'Assault',
    'Kidnapping',
    'Domestic Violence',
  ];
  static const List<String> _mediumCategories = [
    'Snatching',
    'Harassment',
    'Theft',
  ];

  static const List<String> _highKeywords = [
    'gun', 'weapon', 'knife', 'blood', 'unconscious', 'shot', 'stabbed',
    'kidnap', 'trapped', 'fire', 'attacked', 'dying', 'life threat',
    'bleeding', 'assault',
  ];
  static const List<String> _mediumKeywords = [
    'threat', 'chase', 'following', 'scared', 'harass', 'stolen',
    'broke in', 'suspicious', 'yelling',
  ];

  /// Returns 'High', 'Medium', or 'Low'.
  static String classify({
    required String category,
    required String title,
    required String description,
  }) {
    int score = 0;
    final text = '$title $description'.toLowerCase();

    if (_highCategories.contains(category)) {
      score += 5;
    } else if (_mediumCategories.contains(category)) {
      score += 3;
    } else {
      score += 1;
    }

    for (final kw in _highKeywords) {
      if (text.contains(kw)) score += 3;
    }
    for (final kw in _mediumKeywords) {
      if (text.contains(kw)) score += 1;
    }

    if (score >= 7) return 'High';
    if (score >= 4) return 'Medium';
    return 'Low';
  }
}
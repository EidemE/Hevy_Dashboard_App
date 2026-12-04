/// Exercise type helpers.
class ExerciseUtils {
  // Comparés au nom en minuscules : "Dips (Lesté)", "Hyperextension Lestée",
  // "Traction (Assistée)", "Pull Up (Assisted)", "Dip (Weighted)"...
  static const List<String> _weightedTokens = ['lesté', 'weighted'];
  static const List<String> _assistedTokens = ['assisté', 'assisted'];

  static bool _containsAny(String exerciseName, List<String> tokens) {
    final lowerName = exerciseName.toLowerCase();
    return tokens.any(lowerName.contains);
  }

  static bool isWeighted(String exerciseName) {
    return _containsAny(exerciseName, _weightedTokens);
  }

  static bool isAssisted(String exerciseName) {
    return _containsAny(exerciseName, _assistedTokens);
  }

  static bool isDualChart(String exerciseName) {
    return isWeighted(exerciseName) || isAssisted(exerciseName);
  }

  static bool isClassic(String exerciseName) {
    return !isDualChart(exerciseName);
  }
}

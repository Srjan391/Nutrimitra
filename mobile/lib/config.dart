/// Backend address. 10.0.2.2 is the host machine as seen from the Android emulator.
/// On a real phone run with: `flutter run --dart-define=API_BASE_URL=http://YOUR_PC_IP:8000`
const apiBaseUrl = String.fromEnvironment('API_BASE_URL', defaultValue: 'http://10.0.2.2:8000');

/// Below this top-guess confidence the app skips the guesses and goes straight to manual search.
const dishConfidenceThreshold = 0.6;

import 'diary.dart';

const activityLevels = {
  'sedentary': 'Sedentary (little or no exercise)',
  'light': 'Light (exercise 1–3 days a week)',
  'moderate': 'Moderate (exercise 3–5 days a week)',
  'active': 'Active (exercise 6–7 days a week)',
  'very_active': 'Very active (hard physical work or training)',
};

const goals = {'lose': 'Lose weight', 'maintain': 'Maintain', 'gain': 'Gain weight'};

class UserInfo {
  const UserInfo({required this.email, required this.hasProfile});

  final String email;
  final bool hasProfile;

  factory UserInfo.fromJson(Map<String, dynamic> j) =>
      UserInfo(email: j['email'] as String, hasProfile: j['has_profile'] as bool);
}

class Profile {
  const Profile({
    required this.sex,
    required this.dateOfBirth,
    required this.heightCm,
    required this.weightKg,
    required this.activityLevel,
    required this.goal,
  });

  final String sex;
  final DateTime dateOfBirth;
  final double heightCm;
  final double weightKg;
  final String activityLevel;
  final String goal;

  Map<String, dynamic> toJson() => {
        'sex': sex,
        'date_of_birth': isoDate(dateOfBirth),
        'height_cm': heightCm,
        'weight_kg': weightKg,
        'activity_level': activityLevel,
        'goal': goal,
      };

  factory Profile.fromJson(Map<String, dynamic> j) => Profile(
        sex: j['sex'] as String,
        dateOfBirth: DateTime.parse(j['date_of_birth'] as String),
        heightCm: (j['height_cm'] as num).toDouble(),
        weightKg: (j['weight_kg'] as num).toDouble(),
        activityLevel: j['activity_level'] as String,
        goal: j['goal'] as String,
      );
}

class ProfileWithTarget {
  const ProfileWithTarget({required this.profile, required this.target});

  final Profile profile;
  final Target target;

  factory ProfileWithTarget.fromJson(Map<String, dynamic> j) => ProfileWithTarget(
        profile: Profile.fromJson(j['profile'] as Map<String, dynamic>),
        target: Target.fromJson(j['target'] as Map<String, dynamic>),
      );
}

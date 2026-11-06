class UserProfile {
  const UserProfile({
    required this.birthDate,
    required this.gender,
    required this.heightCm,
    required this.weightKg,
  });

  static const recordId = 'profile';
  static const recordKind = 'profile';

  final DateTime birthDate;
  final String gender;
  final double heightCm;
  final double weightKg;

  bool get isComplete =>
      gender.isNotEmpty &&
      heightCm > 0 &&
      weightKg > 0 &&
      birthDate.year > 1900;

  int get age {
    final now = DateTime.now();
    var value = now.year - birthDate.year;
    if (now.month < birthDate.month ||
        (now.month == birthDate.month && now.day < birthDate.day)) {
      value--;
    }
    return value;
  }

  Map<String, dynamic> toJson() => {
    'birthDate': _dateOnly(birthDate),
    'gender': gender,
    'heightCm': heightCm,
    'weightKg': weightKg,
  };

  factory UserProfile.fromJson(Map<String, dynamic> json) {
    return UserProfile(
      birthDate: DateTime.parse(json['birthDate'] as String),
      gender: json['gender'] as String,
      heightCm: (json['heightCm'] as num).toDouble(),
      weightKg: (json['weightKg'] as num).toDouble(),
    );
  }

  static String _dateOnly(DateTime value) {
    final month = value.month.toString().padLeft(2, '0');
    final day = value.day.toString().padLeft(2, '0');
    return '${value.year}-$month-$day';
  }
}

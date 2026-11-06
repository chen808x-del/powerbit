import 'package:flutter_test/flutter_test.dart';
import 'package:powerlifting_tracker/features/profile/user_profile.dart';

void main() {
  test('calculates current age and profile completeness', () {
    final profile = UserProfile(
      birthDate: DateTime(2000, 1, 1),
      gender: '男',
      heightCm: 180,
      weightKg: 90,
    );

    expect(profile.isComplete, isTrue);
    expect(profile.age, greaterThanOrEqualTo(25));
  });

  test('serializes dates without timezone drift', () {
    final profile = UserProfile(
      birthDate: DateTime(1995, 12, 31),
      gender: '其他',
      heightCm: 172.5,
      weightKg: 70,
    );

    final restored = UserProfile.fromJson(profile.toJson());

    expect(restored.birthDate.year, 1995);
    expect(restored.birthDate.month, 12);
    expect(restored.birthDate.day, 31);
    expect(restored.heightCm, 172.5);
  });
}

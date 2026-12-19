import 'package:equatable/equatable.dart';

import '../enums/app_enums.dart';

class UserProfile extends Equatable {
  const UserProfile({
    required this.id,
    required this.firstName,
    required this.lastName,
    required this.gender,
    required this.mobile,
    required this.userType,
    required this.userStatus,
    this.nickName,
    this.email,
    this.address,
    this.pincode,
    this.birthDate,
    this.anniversaryDate,
    this.isMobileVerify = false,
    this.isEmailVerify = false,
    this.photoUrl,
    this.createdAt,
  });

  final String id;
  final String firstName;
  final String lastName;
  final String? nickName;
  final GenderType gender;
  final String mobile;
  final String? email;
  final String? address;
  final String? pincode;
  final DateTime? birthDate;
  final DateTime? anniversaryDate;
  final bool isMobileVerify;
  final bool isEmailVerify;
  final UserType userType;
  final UserStatus userStatus;
  final String? photoUrl;
  final DateTime? createdAt;

  String get fullName => '$firstName $lastName'.trim();

  String get displayName =>
      (nickName != null && nickName!.trim().isNotEmpty) ? '$fullName ($nickName)' : fullName;

  String? get formattedAddress {
    final addr = address?.trim() ?? '';
    final pin = pincode?.trim() ?? '';
    if (addr.isEmpty && pin.isEmpty) return null;
    if (addr.isEmpty) return pin;
    if (pin.isEmpty) return addr;
    return '$addr - $pin';
  }

  static String formatIsoDate(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';

  factory UserProfile.fromJson(Map<String, dynamic> json) {
    return UserProfile(
      id: (json['id'] ?? json['user_id']) as String,
      firstName: json['first_name'] as String? ?? '',
      lastName: json['last_name'] as String? ?? '',
      nickName: json['nick_name'] as String?,
      gender: GenderType.fromDb(json['gender'] as String? ?? 'MALE'),
      mobile: json['mobile'] as String? ?? '',
      email: json['email'] as String?,
      address: json['address'] as String?,
      pincode: json['pincode'] as String?,
      birthDate: json['birth_date'] != null
          ? DateTime.tryParse(json['birth_date'] as String)
          : null,
      anniversaryDate: json['anniversary_date'] != null
          ? DateTime.tryParse(json['anniversary_date'] as String)
          : null,
      isMobileVerify: json['is_mobile_verify'] as bool? ?? false,
      isEmailVerify: json['is_email_verify'] as bool? ?? false,
      userType: UserType.fromDb(json['user_type'] as String? ?? 'CARPENTER'),
      userStatus: UserStatus.fromDb(json['user_status'] as String? ?? 'PENDING'),
      photoUrl: json['photo_url'] as String?,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'] as String)
          : null,
    );
  }

  UserProfile copyWith({
    String? firstName,
    String? lastName,
    String? nickName,
    GenderType? gender,
    String? mobile,
    String? email,
    String? address,
    String? pincode,
    DateTime? birthDate,
    DateTime? anniversaryDate,
    bool clearAnniversaryDate = false,
    UserStatus? userStatus,
    String? photoUrl,
  }) {
    return UserProfile(
      id: id,
      firstName: firstName ?? this.firstName,
      lastName: lastName ?? this.lastName,
      nickName: nickName ?? this.nickName,
      gender: gender ?? this.gender,
      mobile: mobile ?? this.mobile,
      email: email ?? this.email,
      address: address ?? this.address,
      pincode: pincode ?? this.pincode,
      birthDate: birthDate ?? this.birthDate,
      anniversaryDate: clearAnniversaryDate
          ? null
          : (anniversaryDate ?? this.anniversaryDate),
      isMobileVerify: isMobileVerify,
      isEmailVerify: isEmailVerify,
      userType: userType,
      userStatus: userStatus ?? this.userStatus,
      photoUrl: photoUrl ?? this.photoUrl,
      createdAt: createdAt,
    );
  }

  @override
  List<Object?> get props => [
        id,
        firstName,
        lastName,
        nickName,
        gender,
        mobile,
        email,
        address,
        pincode,
        birthDate,
        anniversaryDate,
        isMobileVerify,
        isEmailVerify,
        userType,
        userStatus,
        photoUrl,
        createdAt,
      ];
}

import 'package:dental_app/core/features/members/domain/entity/member.dart';

class MemberModel extends Member {
  MemberModel({
    int? membreId,
    required String name,
    required String phone,
    required String addresse,
    int? userId,
    int? bureauId,
    String? posteId,
    DateTime? dateAdhesion,
    String? carteMembre,
    int? roleId,
    String? role,
    String? situationMatrimoniale,
    String? photoUrl,
  }) : super(
          membreId: membreId,
          userId: userId,
          username: name,
          tel: phone,
          addresse: addresse,
          bureauId: bureauId,
          posteId: posteId,
          dateAdhesion: dateAdhesion,
          carteMembre: carteMembre,
          roleId: roleId,
          role: role,
          situationMatrimoniale: situationMatrimoniale,
          photoUrl: photoUrl,
        );

  factory MemberModel.fromJson(Map<String, dynamic> json) {
    return MemberModel(
      membreId: json['memberId']?.toInt() ?? null,
      userId: json['userId']?.toInt() ?? null,
      name: json['username'] ?? '',
      phone: json['tel'] ?? '',
      addresse: json['adresse'] ?? '',
      bureauId: json['bureauId']?.toInt() ?? null,
      posteId: json['posteId']?.toString(),
      dateAdhesion: json['dateAdhesion'] != null
          ? DateTime.tryParse(json['dateAdhesion'])
          : null,
      carteMembre: json['carteMembre']?.toString(),
      roleId: json['roleId']?.toInt() ?? null,
      role: json['role']?.toString() ?? json['roleName']?.toString(),
      situationMatrimoniale: json['situationMatrimoniale']?.toString(),
      photoUrl: json['photoUrl']?.toString(),
    );
  }

  @override
  String toString() {
    return 'Member(id: $membreId, username: $username)';
  }

  Map<String, dynamic> toJson() {
    return {
      'memberId': membreId,
      'userId': userId,
      'username': username,
      'tel': tel,
      'email': tel,
      'adresse': addresse,
      'bureauId': bureauId,
      'posteId': posteId,
      'dateAdhesion': dateAdhesion?.toIso8601String(),
      'carteMembre': carteMembre,
      'situationMatrimoniale': situationMatrimoniale,
    };
  }

  factory MemberModel.fromEntity(Member member) {
    return MemberModel(
      membreId: member.membreId,
      name: member.username,
      phone: member.tel,
      addresse: member.addresse,
      bureauId: member.bureauId,
      posteId: member.posteId,
      dateAdhesion: member.dateAdhesion,
      carteMembre: member.carteMembre,
      roleId: member.roleId,
      role: member.role,
      situationMatrimoniale: member.situationMatrimoniale,
      photoUrl: member.photoUrl,
    );
  }
}

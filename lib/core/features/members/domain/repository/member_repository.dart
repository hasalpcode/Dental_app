import 'dart:io';
import 'package:dental_app/core/features/members/domain/entity/member.dart';

abstract class MemberRepository {
  Future<List<Member>> getMembers();
  Future<Member?> getMemberByUserId(int userId);
  Future<Member> addMember(Member member);
  Future<Member> updateMember(Member member);
  Future<void> deleteMember(int id);

  /// Upload la photo d'identité du membre et retourne son URL Cloudinary.
  Future<String> uploadMemberPhoto(int memberId, File photo);
}

import 'package:dental_app/core/features/members/domain/entity/member.dart';
import 'package:dental_app/core/features/members/domain/repository/member_repository.dart';

class GetMyMember {
  final MemberRepository repository;

  GetMyMember(this.repository);

  Future<Member?> call(int userId) async {
    return await repository.getMemberByUserId(userId);
  }
}

import 'dart:convert';
import 'dart:io';
import 'package:dental_app/core/features/members/data/member_model.dart';
import 'package:dental_app/core/helpers/api_client.dart';
import 'package:dental_app/core/helpers/user_storage.dart';
import 'package:flutter/foundation.dart' show kDebugMode;

class MemberRemoteDataSource {
  final ApiClient client;

  MemberRemoteDataSource(this.client);

  /// Résout un role_id par son nom via GET /user-service/roles, plutôt que
  /// de coder en dur un id - un id en dur (USER=1) avait déjà fait créer
  /// tous les nouveaux membres en ADMIN en prod, le role_id réel de USER
  /// n'étant pas le même sur toutes les bases.
  Future<int> _resolveRoleId(String name) async {
    final response = await client.get('/user-service/roles');
    if (response.statusCode != 200) {
      throw Exception(
          'Erreur récupération des rôles: ${response.statusCode} - ${response.body}');
    }
    final List data = jsonDecode(response.body);
    for (final r in data) {
      if ((r['name'] ?? '').toString().toUpperCase() == name) {
        return r['roleId'] as int;
      }
    }
    throw Exception('Rôle "$name" introuvable côté backend');
  }

  Future<List<MemberModel>> getMembers() async {
    final response = await client.get('/member-service/api/membres');

    if (kDebugMode) {
      print("STATUS: ${response.statusCode}");
      print("BODY: ${response.body}");
    }

    if (response.statusCode == 200) {
      final List data = jsonDecode(response.body);
      return data.map((e) => MemberModel.fromJson(e)).toList();
    } else {
      throw Exception('Erreur récupération membres: ${response.statusCode}');
    }
  }

  /// Null si cet utilisateur n'a aucune fiche membre associée.
  Future<MemberModel?> getMemberByUserId(int userId) async {
    final response =
        await client.get('/member-service/api/membres/by-user/$userId');

    if (response.statusCode == 404) return null;
    if (response.statusCode == 200) {
      return MemberModel.fromJson(jsonDecode(response.body));
    }
    throw Exception('Erreur récupération du membre: ${response.statusCode}');
  }

  Future<MemberModel> addMember(MemberModel member) async {
    final addUserMember = await client.post(
      '/user-service/auth/register',
      body: {
        "username": member.username,
        "email": member.tel,
        "password": "1234",
        "role": "USER",
      },
    );
    if (kDebugMode) {
      print("ADD USER BODY: ${addUserMember.body}");
      print("ADD USER STATUS: ${addUserMember.statusCode}");
    }
    if (addUserMember.statusCode != 200 && addUserMember.statusCode != 201) {
      throw Exception(
          'Erreur création utilisateur pour membre: ${addUserMember.statusCode} - ${addUserMember.body}');
    } else {
      member.userId = jsonDecode(addUserMember.body)['userId'];
    }

    // Sans Membership, ce User ne pourrait jamais se connecter au tenant
    // courant (rejeté "aucun accès à ce tenant" au login).
    final tenantId = await UserStorage.getTenantId();
    if (tenantId == null) throw Exception('Tenant introuvable');

    final userRoleId = await _resolveRoleId('USER');

    final membershipResponse = await client.post(
      '/user-service/memberships',
      body: {
        "tenantId": tenantId,
        "userId": member.userId,
        "roleId": userRoleId,
      },
    );
    if (membershipResponse.statusCode != 200 &&
        membershipResponse.statusCode != 201) {
      throw Exception(
          'Erreur création accès pour membre: ${membershipResponse.statusCode} - ${membershipResponse.body}');
    }

    if (kDebugMode) {
      print("Creating member with userId: ${member.userId}");
      print("Member data: ${member.toJson()}");
    }
    final response = await client.post(
      '/member-service/api/membres',
      body: member.toJson(),
    );

    if (kDebugMode) {
      print("ADD STATUS: ${response.statusCode}");
      print("ADD BODY: ${response.body}");
    }

    if (response.statusCode == 200 || response.statusCode == 201) {
      return MemberModel.fromJson(jsonDecode(response.body));
    } else {
      throw Exception('Erreur ajout membre: ${response.statusCode}'
          '- ${response.body}');
    }
  }

  Future<MemberModel> updateMember(MemberModel member) async {
    final response = await client.put(
      '/member-service/api/membres/${member.membreId}',
      body: member.toJson(),
    );

    if (kDebugMode) {
      print("UPDATE STATUS: ${response.statusCode}");
      print("UPDATE BODY: ${response.body}");
    }

    if (response.statusCode == 200) {
      return MemberModel.fromJson(jsonDecode(response.body));
    } else {
      throw Exception('Erreur update membre: ${response.statusCode}');
    }
  }

  Future<void> deleteMember(int id) async {
    final response = await client.delete('/member-service/api/membres/$id');

    if (response.statusCode != 200 && response.statusCode != 204) {
      throw Exception('Erreur suppression membre: ${response.statusCode}');
    }
  }

  /// Upload la photo d'identité d'un membre (remplace l'ancienne côté
  /// backend) — voir POST /api/membrephotos/{memberId}/photo, chemin
  /// volontairement distinct de /api/membres (réservé ADMIN en écriture).
  /// Retourne l'URL Cloudinary de la nouvelle photo.
  Future<String> uploadMemberPhoto(int memberId, File photo) async {
    final streamed = await client.multipartUpload(
      '/member-service/api/membrephotos/$memberId/photo',
      file: photo,
      fileField: 'file',
    );

    final body = await streamed.stream.bytesToString();
    if (streamed.statusCode != 200 && streamed.statusCode != 201) {
      throw Exception('Erreur upload photo: ${streamed.statusCode} - $body');
    }
    return jsonDecode(body)['photoUrl'] as String;
  }
}

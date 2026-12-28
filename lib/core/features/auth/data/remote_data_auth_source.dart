import 'dart:convert';

import 'package:dental_app/core/features/auth/data/membership_model.dart';
import 'package:dental_app/core/features/auth/data/role_option_model.dart';
import 'package:dental_app/core/features/auth/data/tenant_option_model.dart';
import 'package:dental_app/core/features/auth/data/user_model.dart';
import 'package:dental_app/core/helpers/api_client.dart' show ApiClient, ApiException;
import 'package:dental_app/core/helpers/user_storage.dart';

class AuthRemoteDataSource {
  final ApiClient client;

  AuthRemoteDataSource(this.client);

  /// Liste des rôles disponibles (table globale) — permet de résoudre un
  /// role_id par nom plutôt que de le coder en dur côté client.
  Future<List<RoleOption>> getRoles() async {
    final response = await client.get('/user-service/roles');

    if (response.statusCode == 200) {
      final List data = jsonDecode(response.body);
      return data.map((e) => RoleOption.fromJson(e)).toList();
    } else {
      throw Exception(
          'Erreur récupération des rôles disponibles: ${response.statusCode} - ${response.body}');
    }
  }

  /// Change le rôle d'un membre au sein du tenant courant (Membership.role
  /// — celui qui détermine réellement les droits, pas le rôle global
  /// historique de la table user).
  Future<void> updateUserRole(int userId, int roleId) async {
    final tenantId = await UserStorage.getTenantId();
    if (tenantId == null) throw Exception('Tenant introuvable');

    final response = await client.patch(
      '/user-service/memberships/tenant/$tenantId/user/$userId/role/$roleId',
    );

    if (response.statusCode != 200 && response.statusCode != 204) {
      throw Exception(
          'Erreur modification rôle: ${response.statusCode} - ${response.body}');
    }
  }

  /// Liste les memberships (rôle par utilisateur) du tenant courant, pour
  /// afficher le rôle actuel de chaque membre dans l'écran de gestion des
  /// rôles (réservé à ADMIN).
  Future<List<MembershipModel>> getTenantMemberships() async {
    final tenantId = await UserStorage.getTenantId();
    if (tenantId == null) throw Exception('Tenant introuvable');

    final response =
        await client.get('/user-service/memberships/tenant/$tenantId');

    if (response.statusCode == 200) {
      final List data = jsonDecode(response.body);
      return data.map((e) => MembershipModel.fromJson(e)).toList();
    } else {
      throw Exception(
          'Erreur récupération des rôles: ${response.statusCode} - ${response.body}');
    }
  }

  /// Retrouve les caisses accessibles à ce numéro, avant toute connexion —
  /// permet de résoudre le sous-domaine sans le demander à l'utilisateur.
  Future<List<TenantOption>> resolveTenants(String email) async {
    final response = await client.post(
      '/user-service/auth/resolve-tenant',
      auth: false,
      body: {'email': email},
    );

    if (response.statusCode == 200) {
      final List data = jsonDecode(response.body);
      return data.map((e) => TenantOption.fromJson(e)).toList();
    } else {
      throw ApiException(response.statusCode, response.body);
    }
  }

  Future<UserModel> login(String email, String password) async {

    final response = await client.post(
      '/user-service/auth/login',
      auth: false,
      body: {
        'email': email,
        'password': password,
      },
    );

    if (response.statusCode == 200) {
      return UserModel.fromJson(jsonDecode(response.body));
    } else {
      throw ApiException(response.statusCode, response.body);
    }
  }

  /// Crée une nouvelle caisse (tenant) + son administrateur, et connecte
  /// immédiatement ce dernier — voir POST /auth/signup côté user-service.
  Future<UserModel> signup({
    required String tenantName,
    required String subdomain,
    required String planId,
    required String username,
    required String email,
    required String password,
  }) async {
    final response = await client.post(
      '/user-service/auth/signup',
      auth: false,
      body: {
        'tenantName': tenantName,
        'subdomain': subdomain,
        'planId': planId,
        'username': username,
        'email': email,
        'password': password,
      },
    );

    if (response.statusCode == 200) {
      return UserModel.fromJson(jsonDecode(response.body));
    } else {
      throw ApiException(response.statusCode, response.body);
    }
  }

  /// Change le mot de passe du compte connecté — voir PATCH
  /// /users/{userId}/password côté user-service (vérifie currentPassword
  /// avant d'enregistrer newPassword).
  Future<void> changePassword({
    required int userId,
    required String currentPassword,
    required String newPassword,
  }) async {
    final response = await client.patch(
      '/user-service/users/$userId/password',
      body: {
        'currentPassword': currentPassword,
        'newPassword': newPassword,
        'confirmPassword': newPassword,
      },
    );

    if (response.statusCode != 200) {
      throw ApiException(response.statusCode, response.body);
    }
  }
}

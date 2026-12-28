import 'package:dental_app/core/features/auth/data/remote_data_auth_source.dart';
import 'package:dental_app/core/features/auth/data/role_option_model.dart';
import 'package:dental_app/core/features/auth/providers/auth_provider.dart';
import 'package:dental_app/core/features/members/data/data_remote_source.dart';
import 'package:dental_app/core/features/members/data/member_repository_impl.dart';
import 'package:dental_app/core/features/members/domain/entity/member.dart';
import 'package:dental_app/core/features/members/domain/usecases/get_members.dart';
import 'package:dental_app/core/helpers/api_client.dart';
import 'package:dental_app/core/usecases/curved_appbar.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

const _teal = Color(0xff0b5260);


const List<String> _rolePriority = ['USER', 'COMPTABLE', 'ADMIN'];


class ManageRolesPage extends StatefulWidget {
  const ManageRolesPage({super.key});

  @override
  State<ManageRolesPage> createState() => _ManageRolesPageState();
}

class _ManageRolesPageState extends State<ManageRolesPage> {
  late final AuthRemoteDataSource authDataSource;
  late final GetMembers getMembers;

  bool _isLoading = true;
  String? _error;
  List<Member> _members = [];
  Map<int, String> _roleByUserId = {};
  List<RoleOption> _roles = [];
  int? _updatingUserId;

  @override
  void initState() {
    super.initState();
    authDataSource = AuthRemoteDataSource(ApiClient.instance);
    final memberRepo =
        MemberRepositoryImpl(MemberRemoteDataSource(ApiClient.instance));
    getMembers = GetMembers(memberRepo);
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        getMembers(),
        authDataSource.getTenantMemberships(),
        authDataSource.getRoles(),
      ]);
      final members = results[0] as List<Member>;
      final memberships = results[1] as List;
      final roles = results[2] as List<RoleOption>;

      final roleByUserId = <int, String>{};
      for (final m in memberships) {
        roleByUserId[m.userId as int] = (m.roleName as String).toUpperCase();
      }

      roles.sort((a, b) {
        final ia = _rolePriority.indexOf(a.name);
        final ib = _rolePriority.indexOf(b.name);
        if (ia == -1 && ib == -1) return a.name.compareTo(b.name);
        if (ia == -1) return 1;
        if (ib == -1) return -1;
        return ia.compareTo(ib);
      });

      setState(() {
        _members = members;
        _roleByUserId = roleByUserId;
        _roles = roles;
        _isLoading = false;
      });
    } catch (e) {
      setState(() {
        _error = e.toString();
        _isLoading = false;
      });
    }
  }

  Future<void> _assignRole(Member member, RoleOption role) async {
    final userId = member.userId;
    if (userId == null) return;

    setState(() => _updatingUserId = userId);
    try {
      await authDataSource.updateUserRole(userId, role.roleId);
      setState(() => _roleByUserId[userId] = role.name);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _updatingUserId = null);
    }
  }

  List<Member> _assignableMembers(int? myUserId) {
    // On ne peut pas changer son propre rôle depuis cet écran (pour éviter
    // de se verrouiller soi-même hors de la gestion des rôles).
    return _members.where((m) => m.userId != null && m.userId != myUserId).toList();
  }

  void _openAssignSheet() {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final eligible = _assignableMembers(auth.user?.userId);

    if (eligible.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Aucun membre à qui assigner un rôle.')),
      );
      return;
    }
    if (_roles.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Aucun rôle disponible pour le moment.')),
      );
      return;
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _AssignRoleSheet(
        members: eligible,
        roles: _roles,
        currentRoleOf: (m) => _roleByUserId[m.userId] ?? 'USER',
        onSubmit: (member, role) {
          Navigator.pop(context);
          _assignRole(member, role);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: CurvedAppBar(
        title: 'Gérer les rôles',
        leading: BackButton(onPressed: () => Navigator.pop(context)),
      ),
      floatingActionButton: FloatingActionButton(
        backgroundColor: _teal,
        onPressed: _openAssignSheet,
        child: const Icon(Icons.add, color: Colors.white),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(_error!, textAlign: TextAlign.center),
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _load,
                  child: _buildList(),
                ),
    );
  }

  Widget _buildList() {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final myUserId = auth.user?.userId;

    // Vide par défaut : seuls les membres ayant un rôle autre que USER
    // apparaissent ici. Assigner un nouveau rôle se fait via le bouton "+".
    final special = _assignableMembers(myUserId)
        .where((m) => (_roleByUserId[m.userId] ?? 'USER') != 'USER')
        .toList();

    if (special.isEmpty) {
      return LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.shield_outlined,
                        size: 48, color: Colors.grey.shade400),
                    const SizedBox(height: 12),
                    const Text(
                      'Aucun rôle spécial assigné',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Utilisez le bouton + pour assigner un rôle (ADMIN, COMPTABLE...) à un membre.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: special.length,
      itemBuilder: (context, index) {
        final member = special[index];
        final currentRole = _roleByUserId[member.userId] ?? 'USER';
        final isUpdating = _updatingUserId == member.userId;

        return Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.grey[200]!),
          ),
          child: Row(
            children: [
              CircleAvatar(
                backgroundColor: _teal.withOpacity(0.12),
                child: Text(
                  member.displayName.isNotEmpty
                      ? member.displayName[0].toUpperCase()
                      : '?',
                  style: const TextStyle(
                      color: _teal, fontWeight: FontWeight.bold),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(member.displayName,
                    style: const TextStyle(fontWeight: FontWeight.w600)),
              ),
              if (isUpdating)
                const SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else
                DropdownButton<RoleOption>(
                  value: _roles.firstWhere(
                    (r) => r.name == currentRole,
                    orElse: () => _roles.first,
                  ),
                  underline: const SizedBox(),
                  items: _roles
                      .map((role) => DropdownMenuItem(
                          value: role, child: Text(role.name)))
                      .toList(),
                  onChanged: (role) {
                    if (role != null && role.name != currentRole) {
                      _assignRole(member, role);
                    }
                  },
                ),
            ],
          ),
        );
      },
    );
  }
}

// ── Choix membre + rôle ──────────────────────────────────────────────────

class _AssignRoleSheet extends StatefulWidget {
  final List<Member> members;
  final List<RoleOption> roles;
  final String Function(Member) currentRoleOf;
  final void Function(Member member, RoleOption role) onSubmit;

  const _AssignRoleSheet({
    required this.members,
    required this.roles,
    required this.currentRoleOf,
    required this.onSubmit,
  });

  @override
  State<_AssignRoleSheet> createState() => _AssignRoleSheetState();
}

class _AssignRoleSheetState extends State<_AssignRoleSheet> {
  Member? _selectedMember;
  RoleOption? _selectedRole;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            const Text('Assigner un rôle',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
            const SizedBox(height: 20),

            DropdownButtonFormField<Member>(
              value: _selectedMember,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Membre',
                border: OutlineInputBorder(),
              ),
              items: widget.members
                  .map((m) => DropdownMenuItem(
                        value: m,
                        child: Text(
                          '${m.displayName} (${widget.currentRoleOf(m)})',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ))
                  .toList(),
              onChanged: (m) => setState(() => _selectedMember = m),
            ),
            const SizedBox(height: 14),

            DropdownButtonFormField<RoleOption>(
              value: _selectedRole,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Rôle',
                border: OutlineInputBorder(),
              ),
              items: widget.roles
                  .map((r) =>
                      DropdownMenuItem(value: r, child: Text(r.name)))
                  .toList(),
              onChanged: (r) => setState(() => _selectedRole = r),
            ),
            const SizedBox(height: 20),

            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton(
                onPressed: (_selectedMember != null && _selectedRole != null)
                    ? () => widget.onSubmit(_selectedMember!, _selectedRole!)
                    : null,
                style: ElevatedButton.styleFrom(
                  backgroundColor: _teal,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
                child: const Text('Valider'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../theme/institutional_theme.dart';
import '../state/app_state.dart';
import '../models/member_model.dart';

class MembersScreen extends StatelessWidget {
  const MembersScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppState>();
    final activeMembers = appState.activeMembers;
    final pastMembers = appState.pastMembers;
    final allTasks = appState.tasks;

    return DefaultTabController(
      length: 2,
      child: Container(
        color: InstitutionalTheme.creamBackground,
        child: Column(
          children: [
            // Header Ribbon
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
              decoration: const BoxDecoration(
                color: InstitutionalTheme.creamSurface,
                border: Border(bottom: BorderSide(color: InstitutionalTheme.borderLedger, width: 1.5)),
              ),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final isCompact = constraints.maxWidth < 560;
                  final info = Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'INSTITUTIONAL MEMBERS ROSTER',
                        style: TextStyle(
                          fontFamily: 'serif',
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.8,
                          color: InstitutionalTheme.primaryNavy,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${activeMembers.length} Active Members • ${pastMembers.length} Past Members (Historical Assignees Preserved)',
                        style: const TextStyle(fontSize: 12, color: InstitutionalTheme.textMuted),
                      ),
                    ],
                  );
                  final btn = appState.isAdmin
                      ? ElevatedButton.icon(
                          onPressed: () => _showMemberDialog(context, appState),
                          icon: const Icon(Icons.person_add, size: 16),
                          label: const Text('ENROLL MEMBER'),
                        )
                      : null;
                  if (isCompact) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        info,
                        if (btn != null) ...[
                          const SizedBox(height: 10),
                          btn,
                        ],
                      ],
                    );
                  }
                  return Row(
                    children: [
                      Expanded(child: info),
                      if (btn != null) ...[
                        const SizedBox(width: 12),
                        btn,
                      ],
                    ],
                  );
                },
              ),
            ),

            // Active vs Past Members Tab Bar
            Container(
              color: Colors.white,
              child: TabBar(
                labelColor: InstitutionalTheme.primaryNavy,
                unselectedLabelColor: InstitutionalTheme.textMuted,
                indicatorColor: InstitutionalTheme.primaryNavy,
                indicatorWeight: 2.5,
                labelStyle: const TextStyle(fontFamily: 'serif', fontSize: 12.5, fontWeight: FontWeight.w700, letterSpacing: 0.5),
                tabs: [
                  Tab(text: 'ACTIVE MEMBERS (${activeMembers.length})'),
                  Tab(text: 'PAST MEMBERS (${pastMembers.length})'),
                ],
              ),
            ),
            const Divider(height: 1),

            // Tab Views: Active Roster vs Archived Past Members
            Expanded(
              child: TabBarView(
                children: [
                  _buildMemberList(
                    context,
                    appState,
                    activeMembers,
                    allTasks,
                    isPastList: false,
                    emptyText: 'No active members currently enrolled.',
                  ),
                  _buildMemberList(
                    context,
                    appState,
                    pastMembers,
                    allTasks,
                    isPastList: true,
                    emptyText: 'No past members archived. Removed members appear here so past meeting tasks retain their assignees.',
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMemberList(
    BuildContext context,
    AppState appState,
    List<Member> members,
    List allTasks, {
    required bool isPastList,
    required String emptyText,
  }) {
    if (members.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(emptyText, textAlign: TextAlign.center, style: const TextStyle(color: InstitutionalTheme.textMuted)),
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: members.length,
      itemBuilder: (context, index) {
        final member = members[index];
        final assignedCount = allTasks
            .where((t) => !t.isDeleted && t.assignedMemberIds.contains(member.id))
            .length;

        return Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            color: Colors.white,
            border: Border.all(
              color: isPastList ? Colors.grey[300]! : InstitutionalTheme.borderLedger,
            ),
            borderRadius: BorderRadius.circular(3),
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final isCompact = constraints.maxWidth < 560;
              final profileRow = Row(
                children: [
                  CircleAvatar(
                    radius: 20,
                    backgroundColor: isPastList ? Colors.grey[500] : InstitutionalTheme.primaryNavy,
                    child: Text(
                      member.name.isNotEmpty ? member.name[0] : '?',
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              member.name,
                              style: TextStyle(
                                fontFamily: 'serif',
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: isPastList ? Colors.grey[700] : InstitutionalTheme.primaryNavy,
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: isPastList ? const Color(0xFFFEF3C7) : InstitutionalTheme.bgCompleted,
                                borderRadius: BorderRadius.circular(2),
                              ),
                              child: Text(
                                isPastList ? 'PAST MEMBER' : 'ACTIVE',
                                style: TextStyle(
                                  color: isPastList ? const Color(0xFF92400E) : InstitutionalTheme.statusCompleted,
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '${member.designation} • ${member.email}',
                          style: const TextStyle(fontSize: 12, color: InstitutionalTheme.textMuted),
                        ),
                      ],
                    ),
                  ),
                ],
              );

              final actionsWrap = Wrap(
                spacing: 4,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: InstitutionalTheme.creamSurface,
                      border: Border.all(color: InstitutionalTheme.borderLedger),
                      borderRadius: BorderRadius.circular(2),
                    ),
                    child: Text(
                      '$assignedCount Tasks Assigned',
                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: InstitutionalTheme.primaryNavy),
                    ),
                  ),
                  if (appState.isAdmin) ...[
                    IconButton(
                      tooltip: 'Edit Member / Reset Password',
                      icon: const Icon(Icons.edit, size: 18, color: InstitutionalTheme.primaryNavy),
                      onPressed: () => _showMemberDialog(context, appState, existing: member),
                    ),
                    if (!isPastList) ...[
                      IconButton(
                        tooltip: 'Change Member Password (Admin Only)',
                        icon: const Icon(Icons.vpn_key_outlined, size: 18, color: InstitutionalTheme.goldDark),
                        onPressed: () => _showResetPasswordDialog(context, appState, member),
                      ),
                      IconButton(
                        tooltip: 'Remove to Past Members List',
                        icon: const Icon(Icons.person_remove_outlined, size: 20, color: InstitutionalTheme.statusEliminated),
                        onPressed: () => _confirmDeleteMember(context, appState, member),
                      ),
                    ] else
                      OutlinedButton.icon(
                        onPressed: () {
                          appState.restoreMember(member.id);
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('${member.name} restored to Active Members.'),
                              backgroundColor: InstitutionalTheme.statusCompleted,
                            ),
                          );
                        },
                        icon: const Icon(Icons.restore, size: 16, color: InstitutionalTheme.statusCompleted),
                        label: const Text('RESTORE', style: TextStyle(fontSize: 11, color: InstitutionalTheme.statusCompleted)),
                      ),
                  ],
                ],
              );

              if (isCompact) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    profileRow,
                    const SizedBox(height: 10),
                    actionsWrap,
                  ],
                );
              }

              return Row(
                children: [
                  Expanded(child: profileRow),
                  const SizedBox(width: 10),
                  actionsWrap,
                ],
              );
            },
          ),
        );
      },
    );
  }

  void _showMemberDialog(BuildContext context, AppState appState, {Member? existing}) {
    if (!appState.isAdmin) return;
    final nameController = TextEditingController(text: existing?.name ?? '');
    final emailController = TextEditingController(text: existing?.email ?? '');
    final usernameController = TextEditingController(
      text: (existing?.email ?? '').contains('@') ? existing!.email.split('@').first : (existing?.email ?? ''),
    );
    final desigController = TextEditingController(text: existing?.designation ?? 'Member');
    final passwordController = TextEditingController();
    String? errorMsg;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => Dialog(
          backgroundColor: InstitutionalTheme.creamCard,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(3),
            side: const BorderSide(color: InstitutionalTheme.borderLedger),
          ),
          child: SingleChildScrollView(
            child: Container(
              padding: const EdgeInsets.all(24),
              constraints: const BoxConstraints(maxWidth: 500),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    existing == null ? 'ENROLL INSTITUTIONAL MEMBER & ACCOUNT' : 'EDIT MEMBER RECORD & CREDENTIALS',
                    style: const TextStyle(
                      fontFamily: 'serif',
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: InstitutionalTheme.primaryNavy,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Email/Username and Password defined here allow this Member to sign in.',
                    style: TextStyle(fontSize: 11.5, color: InstitutionalTheme.textMuted),
                  ),
                  const SizedBox(height: 12),
                  const Divider(),
                  const SizedBox(height: 12),
                  if (errorMsg != null) ...[
                    Container(
                      padding: const EdgeInsets.all(10),
                      margin: const EdgeInsets.only(bottom: 12),
                      decoration: BoxDecoration(
                        color: InstitutionalTheme.bgEliminated,
                        border: Border.all(color: InstitutionalTheme.statusEliminated),
                      ),
                      child: Text(
                        errorMsg!,
                        style: const TextStyle(color: InstitutionalTheme.statusEliminated, fontSize: 12),
                      ),
                    ),
                  ],
                  TextField(
                    controller: nameController,
                    decoration: const InputDecoration(labelText: 'Full Name with Title *', hintText: 'e.g. Dr. Arthur Pendelton'),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: emailController,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(
                      labelText: 'Login Email (Defined by Admin) *',
                      hintText: 'e.g. pendelton@institution.gov',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: usernameController,
                    decoration: const InputDecoration(
                      labelText: 'Login Username (Optional shortcut)',
                      hintText: 'Auto-derived from email if blank',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: desigController,
                    decoration: const InputDecoration(labelText: 'Designation / Office', hintText: 'e.g. Committee Member'),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: passwordController,
                    obscureText: true,
                    decoration: InputDecoration(
                      labelText: existing == null
                          ? 'Initial Account Password * (min 4 chars)'
                          : 'New Password (optional - leave blank to keep)',
                      hintText: 'Admin sets member account password',
                      prefixIcon: const Icon(Icons.lock_outline, size: 18),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      OutlinedButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('CANCEL')),
                      const SizedBox(width: 10),
                      ElevatedButton(
                        onPressed: () async {
                          final name = nameController.text.trim();
                          final email = emailController.text.trim();
                          final pw = passwordController.text.trim();
                          if (name.isEmpty) {
                            setDialogState(() => errorMsg = 'Full name is required.');
                            return;
                          }
                          if (existing == null && (email.isEmpty || pw.length < 4)) {
                            setDialogState(() => errorMsg = 'Email and a password (min 4 characters) are required to enroll a member account.');
                            return;
                          }
                          if (pw.isNotEmpty && pw.length < 4) {
                            setDialogState(() => errorMsg = 'Password must be at least 4 characters.');
                            return;
                          }
                          final err = await appState.enrollOrUpdateMemberAccount(
                            existingMember: existing,
                            name: name,
                            email: email,
                            username: usernameController.text.trim(),
                            designation: desigController.text.trim(),
                            password: pw.isNotEmpty ? pw : null,
                          );
                          if (ctx.mounted) Navigator.of(ctx).pop();
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  err ?? (existing == null ? 'Member & login account created.' : 'Member record updated.'),
                                ),
                                backgroundColor: err == null ? InstitutionalTheme.statusCompleted : InstitutionalTheme.primaryNavy,
                              ),
                            );
                          }
                        },
                        child: Text(existing == null ? 'ENROLL & CREATE ACCOUNT' : 'UPDATE RECORD'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _showResetPasswordDialog(BuildContext context, AppState appState, Member member) {
    if (!appState.isAdmin) return;
    final pwController = TextEditingController();
    String? errMsg;
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: InstitutionalTheme.creamCard,
          title: Text(
            'SET PASSWORD: ${member.name.toUpperCase()}',
            style: const TextStyle(fontFamily: 'serif', fontSize: 15, color: InstitutionalTheme.primaryNavy),
          ),
          content: SizedBox(
            width: 400,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Account Email: ${member.email.isEmpty ? 'Not assigned (Edit member first)' : member.email}',
                  style: const TextStyle(fontSize: 12, color: InstitutionalTheme.textMuted),
                ),
                const SizedBox(height: 12),
                if (errMsg != null) ...[
                  Text(errMsg!, style: const TextStyle(color: InstitutionalTheme.statusEliminated, fontSize: 12)),
                  const SizedBox(height: 8),
                ],
                TextField(
                  controller: pwController,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'New Member Password *',
                    hintText: 'Minimum 4 characters',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            OutlinedButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('CANCEL')),
            ElevatedButton(
              onPressed: () async {
                final pw = pwController.text.trim();
                if (pw.length < 4) {
                  setDialogState(() => errMsg = 'Password must be at least 4 characters.');
                  return;
                }
                final res = await appState.changeMemberPassword(member: member, newPassword: pw);
                if (ctx.mounted) Navigator.of(ctx).pop();
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(res ?? 'Member password updated by Admin.'),
                      backgroundColor: res == null ? InstitutionalTheme.statusCompleted : InstitutionalTheme.primaryNavy,
                    ),
                  );
                }
              },
              child: const Text('UPDATE PASSWORD'),
            ),
          ],
        ),
      ),
    );
  }

  void _confirmDeleteMember(BuildContext context, AppState appState, Member member) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: InstitutionalTheme.creamCard,
        title: const Text(
          'MOVE TO PAST MEMBERS?',
          style: TextStyle(fontFamily: 'serif', color: InstitutionalTheme.primaryNavy, fontSize: 16),
        ),
        content: Text(
          'Move "${member.name}" to the Past Members list?\n\n'
          '• They will no longer appear in future meetings, new task assignments, or active login.\n'
          '• All past meetings and tasks assigned to them will preserve their name and records.',
          style: const TextStyle(fontSize: 13, color: InstitutionalTheme.textBody),
        ),
        actions: [
          OutlinedButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('CANCEL'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: InstitutionalTheme.statusEliminated),
            onPressed: () {
              Navigator.of(ctx).pop();
              appState.deleteMember(member.id);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('Member "${member.name}" moved to Past Members list.'),
                  backgroundColor: InstitutionalTheme.primaryNavy,
                ),
              );
            },
            child: const Text('MOVE TO PAST MEMBERS'),
          ),
        ],
      ),
    );
  }
}

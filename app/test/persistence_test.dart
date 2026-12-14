import 'dart:ui' show Color;
import 'package:flutter_test/flutter_test.dart';
import 'package:meeting_tracker/models/member_model.dart';
import 'package:meeting_tracker/models/meeting_model.dart';
import 'package:meeting_tracker/models/task_model.dart';
import 'package:meeting_tracker/models/activity_log_model.dart';
import 'package:meeting_tracker/models/app_settings_model.dart';
import 'package:meeting_tracker/models/user_account_model.dart';
import 'package:meeting_tracker/state/app_state.dart';
import 'package:meeting_tracker/theme/institutional_theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Persistence & SQLite Row Serialization Tests', () {
    test('Models safely deserialize SQLite INTEGER (0/1) booleans and JSON strings', () {
      final now = DateTime(2026, 11, 25, 10, 30).toIso8601String();

      final memberFromSqlite = Member.fromJson({
        'id': 'mem-sql-1',
        'name': 'Sarah Jenkins',
        'email': 'sarah@institution.gov',
        'designation': 'Legal Counsel',
        'is_active': 1,
        'created_at': now,
        'updated_at': now,
        'version': 2,
        'is_deleted': 0,
        'device_id': 'win-1234',
      });
      expect(memberFromSqlite.isActive, isTrue);
      expect(memberFromSqlite.isDeleted, isFalse);

      final meetingFromSqlite = Meeting.fromJson({
        'id': 'meet-sql-1',
        'meeting_date': now,
        'title': 'Special Council',
        'attendee_member_ids': '["mem-sql-1"]',
        'status': 'In Progress',
        'notes': 'Opening session',
        'created_at': now,
        'updated_at': now,
        'version': 1,
        'is_deleted': 0,
        'device_id': 'win-1234',
      });
      expect(meetingFromSqlite.attendeeMemberIds, ['mem-sql-1']);
      expect(meetingFromSqlite.isDeleted, isFalse);

      final taskFromSqlite = TaskItem.fromJson({
        'id': 'task-sql-1',
        'meeting_id': 'meet-sql-1',
        'parent_task_id': null,
        'title': 'Verify Registry Backup',
        'description': 'Quarterly drill',
        'status': 'Completed',
        'assigned_member_ids': '["mem-sql-1"]',
        'note': 'Verified',
        'origin_meeting_date': now,
        'deadline': now,
        'is_overridden': 1,
        'override_reason': 'Executive Sign-off',
        'override_by': 'Admin',
        'override_at': now,
        'order_index': 0,
        'created_at': now,
        'updated_at': now,
        'version': 3,
        'is_deleted': 0,
        'device_id': 'win-1234',
      });
      expect(taskFromSqlite.isOverridden, isTrue);
      expect(taskFromSqlite.isDeleted, isFalse);
      expect(taskFromSqlite.assignedMemberIds, ['mem-sql-1']);

      final logFromSqlite = ActivityLog.fromJson({
        'id': 'log-sql-1',
        'task_id': 'task-sql-1',
        'meeting_id': 'meet-sql-1',
        'task_title': 'Verify Registry Backup',
        'old_state': 'Pending',
        'new_state': 'Completed',
        'user_id': 'user-admin',
        'user_name': 'Admin',
        'timestamp': now,
        'note': 'Forced completion',
        'is_override': 1,
        'override_reason': 'Executive Sign-off',
        'created_at': now,
        'updated_at': now,
        'version': 1,
        'is_deleted': 0,
        'device_id': 'win-1234',
      });
      expect(logFromSqlite.isOverride, isTrue);
      expect(logFromSqlite.isDeleted, isFalse);
    });

    test('AppSettings serializes and restores Render URL, theme colors, and letterhead cleanly', () {
      final original = AppSettings(
        completionRule: CompletionRuleMode.relaxed,
        serverUrl: 'https://meeting-tracker-api-kb6s.onrender.com',
        userRole: 'Secretary',
        deviceId: 'win-abcd1234',
        enableLetterhead: true,
        letterheadBase64: 'AAAA',
        primaryColorHex: '#5B1E31',
        accentColorHex: '#C49A45',
      );
      final restored = AppSettings.fromJson(original.toJson());
      expect(restored.serverUrl, 'https://meeting-tracker-api-kb6s.onrender.com');
      expect(restored.completionRule, CompletionRuleMode.relaxed);
      expect(restored.enableLetterhead, isTrue);
      expect(restored.primaryColorHex, '#5B1E31');
      expect(restored.deviceId, 'win-abcd1234');
    });

    test('UserAccount offline password hashing verifies correctly and Member cannot alter passwords', () async {
      final hash = UserAccount.hashPasswordOffline('alice@institution.gov', 'SecretPass99');
      final memberAcc = UserAccount(
        id: 'usr-alice',
        email: 'alice@institution.gov',
        username: 'alice',
        name: 'Alice',
        role: 'SECRETARY',
        offlinePasswordHash: hash,
      );
      expect(memberAcc.isAdmin, isFalse);
      expect(memberAcc.verifyPasswordOffline('SecretPass99'), isTrue);
      expect(memberAcc.verifyPasswordOffline('WrongPass'), isFalse);

      // Verify Admin password & Member enrollment rejection for non-Admin
      final appState = AppState(initialAuthenticatedForTest: true);
      appState.updateSettings(appState.settings.copyWith(serverUrl: 'http://127.0.0.1:1'));
      final signInErr = await appState.signIn('admin', 'Admin@123');
      // On unit test offline environment, admin signs in cleanly
      expect(signInErr, isNull);
      expect(appState.isAdmin, isTrue);

      // Enroll a new member account as Admin
      await appState.enrollOrUpdateMemberAccount(
        name: 'Bob Member',
        email: 'bob@institution.gov',
        designation: 'Member',
        password: 'BobPassword1',
      );
      await appState.signOut();
      expect(appState.isAuthenticated, isFalse);

      // Member signs in using username 'bob' defined during enrollment
      final memberSignInErr = await appState.signIn('bob', 'BobPassword1');
      expect(memberSignInErr, isNull);
      expect(appState.isAuthenticated, isTrue);
      expect(appState.isAdmin, isFalse);

      // Member CANNOT change Admin password, Member passwords, or open Settings/Account Activities
      final denyAdminPw = await appState.changeAdminPassword('Hacked123');
      expect(denyAdminPw, contains('Unauthorized'));
      final denyEnroll = await appState.enrollOrUpdateMemberAccount(
        name: 'Eve',
        email: 'eve@institution.gov',
        designation: 'Member',
        password: 'EvePassword1',
      );
      expect(denyEnroll, contains('Unauthorized'));

      appState.setNavIndex(9);
      expect(appState.selectedNavIndex, 0);
      appState.setNavIndex(10);
      expect(appState.selectedNavIndex, 0);

      // Fresh start begins with zero past meetings/tasks while keeping enrolled members
      expect(appState.meetings, isEmpty);
      expect(appState.tasks, isEmpty);
      expect(appState.members.any((m) => m.email == 'bob@institution.gov'), isTrue);

      // Member CANNOT delete last meeting; Admin CAN delete only the last meeting
      final denyDel = await appState.deleteLastMeeting();
      expect(denyDel, contains('Unauthorized'));

      await appState.signOut();
      await appState.signIn('admin', 'Admin@123');
      final bobMember = appState.members.firstWhere((m) => m.email == 'bob@institution.gov');
      final mFirst = appState.startMeeting(DateTime(2026, 11, 20), title: 'First Session');
      appState.addMainTask(title: 'Legacy Task for Bob', assignedMemberIds: [bobMember.id]);
      appState.endMeeting();

      await Future<void>.delayed(const Duration(milliseconds: 10));
      final mSecond = appState.startMeeting(DateTime(2026, 11, 28), title: 'Test Last Session');
      appState.addMainTask(title: 'Temp task in test meeting');
      expect(appState.meetings.length, 2);

      final delErr = await appState.deleteLastMeeting();
      expect(delErr, isNull);
      expect(appState.meetings.length, 1);
      expect(appState.meetings.first.id, mFirst.id);
      expect(appState.meetings.any((m) => m.id == mSecond.id), isFalse);
      expect(appState.tasks.any((t) => t.title == 'Temp task in test meeting'), isFalse);
      expect(appState.tasks.any((t) => t.title == 'Legacy Task for Bob'), isTrue);

      // Admin CAN undo the deleted last meeting from Settings
      expect(appState.canUndoDeleteLastMeeting, isTrue);
      final restoreErr = await appState.undoDeleteLastMeeting();
      expect(restoreErr, isNull);
      expect(appState.meetings.length, 2);
      expect(appState.meetings.any((m) => m.id == mSecond.id), isTrue);
      expect(appState.tasks.any((t) => t.title == 'Temp task in test meeting'), isTrue);

      // Add a new subtask under past meeting mFirst's main task during mSecond
      final pastMainTask = appState.tasks.firstWhere((t) => t.title == 'Legacy Task for Bob');
      final pastNewSub = appState.addSubtask(
        parentTaskId: pastMainTask.id,
        title: 'Past Task New Subtask',
        assignedMemberIds: [bobMember.id],
      )!;
      final orphanSubs = appState.getOrphanNewSubtasksForPastTasks(targetMeeting: mSecond);
      expect(orphanSubs.map((s) => s.id), contains(pastNewSub.id));

      // Edit subtask details (title, assignees, deadline, notes) and verify deadline change is separated from state transfers
      appState.editTask(
        taskId: pastNewSub.id,
        title: 'Past Task New Subtask Updated',
        description: 'Detailed instructions',
        assignedMemberIds: [bobMember.id],
        deadline: DateTime(2026, 12, 20),
        note: 'Urgent follow-up',
      );
      final updatedSub = appState.tasks.firstWhere((t) => t.id == pastNewSub.id);
      expect(updatedSub.title, 'Past Task New Subtask Updated');
      expect(updatedSub.note, 'Urgent follow-up');
      expect(updatedSub.deadline, DateTime(2026, 12, 20));
      expect(appState.getStateTransfersForMeeting(mSecond.id), isEmpty);
      expect(appState.getDeadlineChangesForMeeting(mSecond.id).length, 1);

      // Real state transfer appears strictly in State Transfers and not in Deadline Changes
      appState.updateTaskStatus(pastNewSub.id, 'In Progress');
      expect(appState.getStateTransfersForMeeting(mSecond.id).length, 1);
      expect(appState.getDeadlineChangesForMeeting(mSecond.id).length, 1);

      // Faultily added task in CURRENT active meeting CAN be deleted, whereas PAST meeting task CANNOT be deleted
      expect(appState.canDeleteTaskInActiveMeeting(pastMainTask), isFalse);
      final rejectPastDel = appState.deleteTaskInActiveMeeting(pastMainTask.id);
      expect(rejectPastDel, isNotNull);
      expect(appState.tasks.any((t) => t.id == pastMainTask.id), isTrue);

      final faultyMain = appState.addMainTask(title: 'Mistakenly Added Task');
      appState.addSubtask(parentTaskId: faultyMain!.id, title: 'Mistaken Subtask');
      expect(appState.canDeleteTaskInActiveMeeting(faultyMain), isTrue);
      final okDel = appState.deleteTaskInActiveMeeting(faultyMain.id);
      expect(okDel, isNull);
      expect(appState.tasks.any((t) => t.id == faultyMain.id), isFalse);
      expect(appState.tasks.any((t) => t.title == 'Mistaken Subtask'), isFalse);

      // Removing a member moves them to Past Members while preserving past task assignee lookup
      appState.deleteMember(bobMember.id);
      expect(appState.activeMembers.any((m) => m.id == bobMember.id), isFalse);
      expect(appState.pastMembers.any((m) => m.id == bobMember.id), isTrue);
      expect(appState.getMember(bobMember.id)?.name, 'Bob Member');

      appState.restoreMember(bobMember.id);
      expect(appState.activeMembers.any((m) => m.id == bobMember.id), isTrue);
      expect(appState.pastMembers.any((m) => m.id == bobMember.id), isFalse);

      // Admin theme color updates apply dynamically across InstitutionalTheme; Member cannot alter theme color
      appState.updateSettings(appState.settings.copyWith(primaryColorHex: '#6B1724', accentColorHex: '#C5A059'));
      expect(appState.settings.primaryColorHex, '#6B1724');
      expect(InstitutionalTheme.primaryNavy, const Color(0xFF6B1724));

      // Sign out keeps saved login mail/username & passcode ready for reuse
      await appState.signOut();
      expect(appState.savedLoginIdentifier, 'admin');
      expect(appState.savedLoginPasscode, 'Admin@123');

      // Re-sign in as Admin to test Management (M) vs Principal (P) meeting segregation & attendance
      await appState.signIn('admin', 'Admin@123', rememberCredentials: true);
      final principalMember = appState.addMember(
        name: 'Principal Jiffry',
        email: 'principal@institution.gov',
        designation: 'Principal',
      );
      expect(appState.getMembersForMeetingType('MANAGEMENT').any((m) => m.id == principalMember.id), isFalse);
      expect(appState.getMembersForMeetingType('PRINCIPAL').any((m) => m.id == principalMember.id), isTrue);

      final mPrincipal1 = appState.startMeeting(
        DateTime(2026, 12, 12),
        title: 'Meeting with Principal',
        meetingType: 'PRINCIPAL',
      );
      final pTask = appState.addMainTask(title: 'Principal Farewell Plan')!;
      appState.endMeeting();

      await Future<void>.delayed(const Duration(milliseconds: 10));
      final mMgmtNext = appState.startMeeting(
        DateTime(2026, 12, 14),
        title: 'Regular Management Session',
        meetingType: 'MANAGEMENT',
      );
      final mTask = appState.addMainTask(title: 'Management Budget Check')!;
      // Management meeting MUST carry forward only Management past tasks (not Principal tasks)
      final mgmtCarried = appState.getCarriedForwardTasks(targetMeeting: mMgmtNext);
      expect(mgmtCarried.any((t) => t.id == pTask.id), isFalse);
      expect(mgmtCarried.any((t) => t.id == pastMainTask.id), isTrue);
      appState.endMeeting();

      await Future<void>.delayed(const Duration(milliseconds: 10));
      final mPrincipal2 = appState.startMeeting(
        DateTime(2026, 12, 15),
        title: 'Follow-up Principal Meeting',
        meetingType: 'PRINCIPAL',
      );
      // Principal meeting MUST carry forward ONLY Principal past tasks (not Management tasks)
      final principalCarried = appState.getCarriedForwardTasks(targetMeeting: mPrincipal2);
      expect(principalCarried.any((t) => t.id == pTask.id), isTrue);
      expect(principalCarried.any((t) => t.id == mTask.id), isFalse);
      expect(principalCarried.any((t) => t.id == pastMainTask.id), isFalse);
      appState.endMeeting();

      // Track codes M and P filter Executive Reports tabs cleanly while ALL includes both
      expect(appState.getTaskTrackCode(pTask), 'P');
      expect(appState.getTaskTrackCode(mTask), 'M');
      expect(appState.getMainTasks(trackFilter: 'P').map((t) => t.id), contains(pTask.id));
      expect(appState.getMainTasks(trackFilter: 'P').map((t) => t.id), isNot(contains(mTask.id)));
      expect(appState.getMainTasks(trackFilter: 'M').map((t) => t.id), contains(mTask.id));
      expect(appState.getMainTasks(trackFilter: 'M').map((t) => t.id), isNot(contains(pTask.id)));
      expect(appState.getMainTasks(trackFilter: 'ALL').map((t) => t.id), containsAll([pTask.id, mTask.id]));
      expect(mPrincipal1.isPrincipalMeeting, isTrue);

      await appState.signOut();
      await appState.signIn('bob', 'BobPassword1', rememberCredentials: true);
      expect(appState.isAdmin, isFalse);
      appState.updateSettings(appState.settings.copyWith(primaryColorHex: '#1B4332'));
      expect(appState.settings.primaryColorHex, '#6B1724'); // Unchanged for Member!

      // Reset default theme after test
      await appState.signOut();
      expect(appState.savedLoginIdentifier, 'bob');
      expect(appState.savedLoginPasscode, 'BobPassword1');
      InstitutionalTheme.applySettings(AppSettings());
    });
  });
}

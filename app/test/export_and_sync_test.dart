import 'package:excel/excel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meeting_tracker/models/meeting_model.dart';
import 'package:meeting_tracker/models/task_model.dart';
import 'package:meeting_tracker/models/member_model.dart';
import 'package:meeting_tracker/models/activity_log_model.dart';
import 'package:meeting_tracker/services/export_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Export Service Tests', () {
    late Meeting testMeeting;
    late List<Member> testMembers;
    late List<TaskItem> newTasks;
    late List<TaskItem> carriedTasks;
    late List<ActivityLog> workDoneLogs;

    setUp(() {
      final now = DateTime(2026, 11, 24, 10, 0);

      testMembers = [
        Member(
          id: 'mem-1',
          name: 'Arthur Pendelton',
          email: 'arthur@institution.gov',
          designation: 'Director',
          createdAt: now,
          updatedAt: now,
          deviceId: 'test',
        ),
        Member(
          id: 'mem-2',
          name: 'Eleanor Vance',
          email: 'eleanor@institution.gov',
          designation: 'Secretary',
          createdAt: now,
          updatedAt: now,
          deviceId: 'test',
        ),
      ];

      testMeeting = Meeting(
        id: 'meet-101',
        meetingDate: now,
        title: 'Executive Council Plenary Session',
        attendeeMemberIds: ['mem-1', 'mem-2'],
        status: 'In Progress',
        notes: 'Review of institutional digital infrastructure overhaul.',
        createdAt: now,
        updatedAt: now,
        deviceId: 'test',
      );

      newTasks = [
        TaskItem(
          id: 'task-new-1',
          meetingId: 'meet-101',
          title: 'Deploy Institutional Biometric Terminals',
          status: 'Pending',
          assignedMemberIds: ['mem-1'],
          originMeetingDate: now,
          createdAt: now,
          updatedAt: now,
          deviceId: 'test',
        ),
      ];

      carriedTasks = [
        TaskItem(
          id: 'task-cf-1',
          meetingId: 'meet-past',
          title: 'Upgrade High-Security Vault Sensors',
          status: 'In Progress',
          assignedMemberIds: ['mem-2'],
          originMeetingDate: now.subtract(const Duration(days: 7)),
          createdAt: now.subtract(const Duration(days: 7)),
          updatedAt: now,
          deviceId: 'test',
        ),
      ];

      workDoneLogs = [
        ActivityLog(
          id: 'log-1',
          taskId: 'task-cf-1',
          meetingId: 'meet-101',
          taskTitle: 'Upgrade High-Security Vault Sensors',
          oldState: 'Pending',
          newState: 'In Progress',
          userId: 'mem-2',
          userName: 'Eleanor Vance',
          timestamp: now,
          note: 'Contractors on site commencing inspection',
          createdAt: now,
          updatedAt: now,
          deviceId: 'test',
        ),
      ];
    });

    test('Meeting Proceedings Excel generation creates file buffer with Main Task, Subtask, Past-Task Subtask & Deadline sheet', () async {
      final now = testMeeting.meetingDate;
      final newSubtask = TaskItem(
        id: 'task-new-sub-1',
        meetingId: 'meet-101',
        parentTaskId: 'task-new-1',
        title: 'Procure Fingerprint Readers',
        description: 'Optical biometric scanners x12',
        status: 'Pending',
        assignedMemberIds: ['mem-2'],
        originMeetingDate: now,
        deadline: now.add(const Duration(days: 10)),
        note: 'Vendor quote received',
        createdAt: now,
        updatedAt: now,
        deviceId: 'test',
      );
      final pastTaskNewSub = TaskItem(
        id: 'task-past-sub-1',
        meetingId: 'meet-101',
        parentTaskId: 'task-cf-1',
        title: 'Calibrate Thermal Sensor Array',
        status: 'Pending',
        assignedMemberIds: ['mem-1'],
        originMeetingDate: now,
        deadline: now.add(const Duration(days: 5)),
        note: 'Added during Dec session',
        createdAt: now,
        updatedAt: now,
        deviceId: 'test',
      );
      final deadlineLog = ActivityLog(
        id: 'log-dl-1',
        taskId: 'task-cf-1',
        meetingId: 'meet-101',
        taskTitle: 'Upgrade High-Security Vault Sensors',
        oldState: 'DEADLINE',
        newState: '2026-12-20',
        userId: 'mem-1',
        userName: 'Arthur Pendelton',
        timestamp: now,
        note: 'Deadline changed from Unset to 2026-12-20',
        createdAt: now,
        updatedAt: now,
        deviceId: 'test',
      );

      final allTasks = [...newTasks, newSubtask, ...carriedTasks, pastTaskNewSub];
      final bytes = ExportService.buildMeetingExcelBytes(
        meeting: testMeeting,
        newTasks: [...newTasks, newSubtask],
        newSubtasksForPastTasks: [pastTaskNewSub],
        carriedTasks: [...carriedTasks, pastTaskNewSub],
        workDoneLogs: workDoneLogs,
        deadlineChangeLogs: [deadlineLog],
        allTasks: allTasks,
        members: testMembers,
      );
      final exportPath = await ExportService.exportMeetingToExcel(
        meeting: testMeeting,
        newTasks: [...newTasks, newSubtask],
        newSubtasksForPastTasks: [pastTaskNewSub],
        carriedTasks: [...carriedTasks, pastTaskNewSub],
        workDoneLogs: workDoneLogs,
        deadlineChangeLogs: [deadlineLog],
        allTasks: allTasks,
        members: testMembers,
      );

      expect(exportPath, isNotEmpty);
      expect(exportPath.endsWith('Noon Meeting 2026.11.24.xlsx'), isTrue);
      expect(ExportService.formatMeetingExportBaseName(testMeeting), 'Noon Meeting 2026.11.24');

      final decoded = Excel.decodeBytes(bytes);
      expect(decoded.tables.keys, contains('Section A - New Tasks'));
      expect(decoded.tables.keys, contains('Section C - State Transfers'));
      expect(decoded.tables.keys, contains('Section D - Deadline Changes'));

      final secA = decoded['Section A - New Tasks'];
      // Header row has Main Task (col 0), Subtask (col 1), Description (col 2)
      expect(secA.rows[0][0]?.value?.toString(), 'Main Task');
      expect(secA.rows[0][1]?.value?.toString(), 'Subtask');
      expect(secA.rows[0][2]?.value?.toString(), 'Description');
      // Row 1: New Main Task (Subtask column is '-' with no non-ASCII symbol)
      expect(secA.rows[1][0]?.value?.toString(), 'Deploy Institutional Biometric Terminals');
      expect(secA.rows[1][1]?.value?.toString(), '-');
      // Row 2: Its Subtask (Main Task column is blank, Description column has description)
      expect(secA.rows[2][0]?.value?.toString() ?? '', '');
      expect(secA.rows[2][1]?.value?.toString(), 'Procure Fingerprint Readers');
      expect(secA.rows[2][2]?.value?.toString(), 'Optical biometric scanners x12');
      // Row 3: Past-task new subtask shows past parent once and clean subtask title
      expect(secA.rows[3][0]?.value?.toString(), contains('Upgrade High-Security Vault Sensors'));
      expect(secA.rows[3][1]?.value?.toString(), 'Calibrate Thermal Sensor Array');
      expect(secA.rows[3][8]?.value?.toString(), contains('New subtask added for past meeting task'));
    });

    test('Master Task Ledger Excel generation contains all filtered tasks', () async {
      final allTasks = [...newTasks, ...carriedTasks];
      final exportPath = await ExportService.exportTaskLedgerToExcel(
        tasks: allTasks,
        members: testMembers,
        filterName: 'ALL TASKS',
      );

      expect(exportPath, isNotEmpty);
      expect(exportPath.endsWith('.xlsx'), isTrue);
    });

    test('Executive Period Report Excel generation includes metrics and workload', () async {
      final allTasks = [...newTasks, ...carriedTasks];
      final exportPath = await ExportService.exportReportToExcel(
        months: 3,
        periodTasks: allTasks,
        longPendingTasks: [],
        members: testMembers,
        completionRate: '50.0',
      );

      expect(exportPath, isNotEmpty);
      expect(exportPath.endsWith('.xlsx'), isTrue);
    });
  });
}

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../theme/institutional_theme.dart';
import '../state/app_state.dart';
import '../models/meeting_model.dart';
import '../models/task_model.dart';
import '../models/member_model.dart';
import '../models/activity_log_model.dart';
import '../widgets/status_chip.dart';
import '../widgets/edit_task_dialog.dart';
import '../services/export_service.dart';

class MeetingDetailScreen extends StatefulWidget {
  final Meeting meeting;

  const MeetingDetailScreen({super.key, required this.meeting});

  @override
  State<MeetingDetailScreen> createState() => _MeetingDetailScreenState();
}

class _MeetingDetailScreenState extends State<MeetingDetailScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppState>();
    final meeting = widget.meeting;
    final dateStr = DateFormat('EEEE, MMMM d, yyyy').format(meeting.meetingDate);

    // Four Sections:
    // A) New main tasks (with subtasks) + new subtasks added under past meeting tasks
    final newTasks = appState.getNewTasksForMeeting(targetMeeting: meeting);
    final newSubtasksForPast = appState.getOrphanNewSubtasksForPastTasks(targetMeeting: meeting);
    // B) Past tasks carried forward (with all subtasks & details)
    final carriedTasks = appState.getCarriedForwardTasks(targetMeeting: meeting);
    // C) Strictly state transfers only
    final stateTransferLogs = appState.getStateTransfersForMeeting(meeting.id);
    // D) Separate deadline changes section
    final deadlineChangeLogs = appState.getDeadlineChangesForMeeting(meeting.id);

    return Scaffold(
      backgroundColor: InstitutionalTheme.creamBackground,
      appBar: AppBar(
        title: Text(meeting.title.isNotEmpty ? meeting.title.toUpperCase() : 'MEETING PROCEEDINGS'),
        actions: [
          IconButton(
            tooltip: 'Export Meeting Proceedings (Excel/PDF)',
            icon: const Icon(Icons.download, color: InstitutionalTheme.goldAccent),
            onPressed: () => _showExportMeetingDialog(
              context: context,
              appState: appState,
              meeting: meeting,
              newMainTasks: newTasks,
              newSubtasksForPast: newSubtasksForPast,
              carriedMainTasks: carriedTasks,
              stateTransferLogs: stateTransferLogs,
              deadlineChangeLogs: deadlineChangeLogs,
              members: appState.members,
            ),
          ),
          const SizedBox(width: 12),
        ],
      ),
      body: Column(
        children: [
          // Institutional Banner
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            decoration: const BoxDecoration(
              color: InstitutionalTheme.creamSurface,
              border: Border(bottom: BorderSide(color: InstitutionalTheme.borderLedger, width: 1.5)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 10,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: InstitutionalTheme.primaryNavy,
                              borderRadius: BorderRadius.circular(2),
                            ),
                            child: Text(
                              dateStr.toUpperCase(),
                              style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold, letterSpacing: 0.5),
                            ),
                          ),
                          Text(
                            'STATUS: ${meeting.status.toUpperCase()}',
                            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: InstitutionalTheme.textMuted),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        meeting.title.isNotEmpty ? meeting.title : 'Official Institutional Session',
                        style: const TextStyle(fontFamily: 'serif', fontSize: 18, fontWeight: FontWeight.w700, color: InstitutionalTheme.primaryNavy),
                      ),
                      if (meeting.notes.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(meeting.notes, style: const TextStyle(fontSize: 13, color: InstitutionalTheme.textBody)),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    border: Border.all(color: InstitutionalTheme.borderLedger),
                    borderRadius: BorderRadius.circular(3),
                  ),
                  child: Column(
                    children: [
                      Text(
                        '${meeting.attendeeMemberIds.length}',
                        style: const TextStyle(fontFamily: 'serif', fontSize: 19, fontWeight: FontWeight.bold, color: InstitutionalTheme.primaryNavy),
                      ),
                      const Text('Attendees', style: TextStyle(fontSize: 10.5, color: InstitutionalTheme.textMuted)),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // FOUR PROCEEDINGS SECTIONS
          Container(
            width: double.infinity,
            color: Colors.white,
            child: TabBar(
              controller: _tabController,
              isScrollable: true,
              labelColor: InstitutionalTheme.primaryNavy,
              unselectedLabelColor: InstitutionalTheme.textMuted,
              indicatorColor: InstitutionalTheme.goldAccent,
              indicatorWeight: 3,
              labelStyle: const TextStyle(fontFamily: 'serif', fontWeight: FontWeight.w700, fontSize: 12.5),
              tabs: [
                Tab(text: 'SECTION A: NEW TASKS (${newTasks.length + newSubtasksForPast.length})'),
                Tab(text: 'SECTION B: CARRIED FORWARD (${carriedTasks.length})'),
                Tab(text: 'SECTION C: STATE TRANSFERS (${stateTransferLogs.length})'),
                Tab(text: 'SECTION D: DEADLINE CHANGES (${deadlineChangeLogs.length})'),
              ],
            ),
          ),

          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                _buildSectionANewTasks(context, appState, newTasks, newSubtasksForPast),
                _buildTasksList(
                  context,
                  appState,
                  carriedTasks,
                  'No carried-forward tasks pending from past meetings.',
                  isCarried: true,
                ),
                _buildStateTransfersList(context, stateTransferLogs),
                _buildDeadlineChangesList(context, deadlineChangeLogs),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionANewTasks(
    BuildContext context,
    AppState appState,
    List<TaskItem> newMainTasks,
    List<TaskItem> newSubtasksForPast,
  ) {
    if (newMainTasks.isEmpty && newSubtasksForPast.isEmpty) {
      return const Center(
        child: Text(
          'No new tasks or new subtasks originated in this meeting.',
          style: TextStyle(fontStyle: FontStyle.italic, color: Colors.grey),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        ...newMainTasks.map((task) => _buildMainTaskCard(context, appState, task, isCarried: false)),
        if (newSubtasksForPast.isNotEmpty) ...[
          if (newMainTasks.isNotEmpty) const SizedBox(height: 8),
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xFFFEF3C7),
              border: Border.all(color: const Color(0xFFD97706)),
              borderRadius: BorderRadius.circular(3),
            ),
            child: const Row(
              children: [
                Icon(Icons.low_priority, size: 16, color: Color(0xFF92400E)),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'NEW SUBTASKS ADDED UNDER PAST MEETING MAIN TASKS',
                    style: TextStyle(
                      fontFamily: 'serif',
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF92400E),
                    ),
                  ),
                ),
              ],
            ),
          ),
          ...newSubtasksForPast.map((sub) => _buildPastTaskNewSubtaskCard(context, appState, sub)),
        ],
      ],
    );
  }

  Widget _buildPastTaskNewSubtaskCard(BuildContext context, AppState appState, TaskItem sub) {
    final parent = appState.getParentMainTask(sub);
    final parentTitle = parent?.title ?? 'Past Meeting Main Task';
    final parentOriginStr = parent != null
        ? DateFormat('yyyy-MM-dd').format(parent.originMeetingDate)
        : DateFormat('yyyy-MM-dd').format(sub.originMeetingDate);
    final members = appState.getMembers(sub.assignedMemberIds);
    final assignedText = members.isEmpty ? 'Unassigned' : members.map((m) => m.name).join(', ');
    final initStr = DateFormat('yyyy-MM-dd').format(sub.initiateDate);
    final deadlineStr = sub.deadline != null ? DateFormat('yyyy-MM-dd').format(sub.deadline!) : '-';
    final autoNote = '[New subtask added for past meeting task "$parentTitle" (Origin: $parentOriginStr)]';

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFBEB),
        border: Border.all(color: const Color(0xFFD97706), width: 1.2),
        borderRadius: BorderRadius.circular(3),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: const Color(0xFFFEF3C7),
                  border: Border.all(color: const Color(0xFFD97706)),
                  borderRadius: BorderRadius.circular(2),
                ),
                child: Text(
                  'MAIN TASK (PAST SESSION $parentOriginStr): $parentTitle',
                  style: const TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF92400E),
                  ),
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  StatusChip(status: sub.status, isCompact: true, isOverridden: sub.isOverridden),
                  IconButton(
                    tooltip: 'Edit Subtask Details',
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.edit_outlined, size: 17, color: InstitutionalTheme.primaryNavy),
                    onPressed: () => showEditTaskDialog(context, appState, sub),
                  ),
                  if (appState.canDeleteTaskInActiveMeeting(sub))
                    IconButton(
                      tooltip: 'Delete Subtask Added in This Meeting',
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.delete_outline, size: 17, color: InstitutionalTheme.statusEliminated),
                      onPressed: () => _confirmDeleteActiveTask(context, appState, sub),
                    ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Subtask: ${sub.title}',
            style: const TextStyle(
              fontFamily: 'serif',
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: Color(0xFF78350F),
            ),
          ),
          if (sub.description.isNotEmpty) ...[
            const SizedBox(height: 3),
            Text(sub.description, style: const TextStyle(fontSize: 12, color: InstitutionalTheme.textBody)),
          ],
          const SizedBox(height: 6),
          Wrap(
            spacing: 14,
            runSpacing: 4,
            children: [
              Text('Assigned: $assignedText', style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: InstitutionalTheme.textDark)),
              Text('Initiated: $initStr', style: const TextStyle(fontSize: 11.5, color: InstitutionalTheme.textMuted)),
              Text('Deadline: $deadlineStr', style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: Color(0xFF92400E))),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            sub.note.trim().isNotEmpty ? 'Notes: $autoNote ${sub.note.trim()}' : 'Notes: $autoNote',
            style: const TextStyle(fontSize: 11.5, fontStyle: FontStyle.italic, color: Color(0xFF92400E)),
          ),
        ],
      ),
    );
  }

  Widget _buildTasksList(BuildContext context, AppState appState, List<TaskItem> tasks, String emptyMsg, {bool isCarried = false}) {
    if (tasks.isEmpty) {
      return Center(child: Text(emptyMsg, style: const TextStyle(fontStyle: FontStyle.italic, color: Colors.grey)));
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: tasks.length,
      itemBuilder: (context, index) => _buildMainTaskCard(context, appState, tasks[index], isCarried: isCarried),
    );
  }

  Widget _buildMainTaskCard(BuildContext context, AppState appState, TaskItem task, {required bool isCarried}) {
    final subtasks = appState.getSubtasks(task.id);
    final members = appState.getMembers(task.assignedMemberIds);
    final originStr = DateFormat('yyyy-MM-dd').format(task.originMeetingDate);
    final initStr = DateFormat('yyyy-MM-dd').format(task.initiateDate);
    final deadlineStr = task.deadline != null ? DateFormat('yyyy-MM-dd').format(task.deadline!) : '-';

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: InstitutionalTheme.borderLedger),
        borderRadius: BorderRadius.circular(3),
      ),
      child: ExpansionTile(
        initiallyExpanded: subtasks.isNotEmpty,
        title: Row(
          children: [
            Expanded(
              child: Text(
                'Main Task: ${task.title}',
                style: const TextStyle(fontFamily: 'serif', fontWeight: FontWeight.w700, color: InstitutionalTheme.primaryNavy),
              ),
            ),
            StatusChip(status: task.status, isOverridden: task.isOverridden),
            IconButton(
              tooltip: 'Edit Main Task Details',
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.edit_outlined, size: 17, color: InstitutionalTheme.primaryNavy),
              onPressed: () => showEditTaskDialog(context, appState, task),
            ),
            if (appState.canDeleteTaskInActiveMeeting(task))
              IconButton(
                tooltip: 'Delete Task Added in This Meeting',
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.delete_outline, size: 17, color: InstitutionalTheme.statusEliminated),
                onPressed: () => _confirmDeleteActiveTask(context, appState, task),
              ),
          ],
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 4),
            if (isCarried)
              Text(
                'Carried from session date: $originStr',
                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: InstitutionalTheme.goldDark),
              ),
            Wrap(
              spacing: 12,
              runSpacing: 3,
              children: [
                Text(
                  'Assignees: ${members.isEmpty ? "Unassigned" : members.map((m) => m.name).join(", ")}',
                  style: const TextStyle(fontSize: 11.5, color: InstitutionalTheme.textDark),
                ),
                Text('Initiated: $initStr', style: const TextStyle(fontSize: 11.5, color: InstitutionalTheme.textMuted)),
                Text('Deadline: $deadlineStr', style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: InstitutionalTheme.primaryNavy)),
              ],
            ),
            if (task.description.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Text(task.description, style: const TextStyle(fontSize: 11.5, color: InstitutionalTheme.textBody)),
              ),
            if (task.note.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Text('Docket Note: ${task.note}', style: const TextStyle(fontSize: 11.5, fontStyle: FontStyle.italic, color: InstitutionalTheme.textMuted)),
              ),
          ],
        ),
        children: [
          if (subtasks.isNotEmpty)
            Container(
              width: double.infinity,
              color: InstitutionalTheme.creamSurface,
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'SUBTASKS:',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: InstitutionalTheme.primaryNavy),
                  ),
                  const SizedBox(height: 8),
                  ...subtasks.map((sub) {
                    final subMembers = appState.getMembers(sub.assignedMemberIds);
                    final subAssigned = subMembers.isEmpty ? 'Unassigned' : subMembers.map((m) => m.name).join(', ');
                    final subInit = DateFormat('yyyy-MM-dd').format(sub.initiateDate);
                    final subDeadline = sub.deadline != null ? DateFormat('yyyy-MM-dd').format(sub.deadline!) : '-';
                    final addedInThisMeetingForCarried = isCarried && sub.meetingId == widget.meeting.id;

                    return Container(
                      margin: const EdgeInsets.only(bottom: 6),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: addedInThisMeetingForCarried ? const Color(0xFFFFFBEB) : Colors.white,
                        border: Border.all(
                          color: addedInThisMeetingForCarried ? const Color(0xFFD97706) : InstitutionalTheme.borderLedger,
                        ),
                        borderRadius: BorderRadius.circular(2),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.subdirectory_arrow_right, size: 15, color: InstitutionalTheme.primaryNavy),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  sub.title,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: addedInThisMeetingForCarried ? const Color(0xFF92400E) : InstitutionalTheme.primaryNavy,
                                  ),
                                ),
                              ),
                              StatusChip(status: sub.status, isCompact: true, isOverridden: sub.isOverridden),
                              IconButton(
                                tooltip: 'Edit Subtask Details',
                                visualDensity: VisualDensity.compact,
                                icon: const Icon(Icons.edit_outlined, size: 16, color: InstitutionalTheme.primaryNavy),
                                onPressed: () => showEditTaskDialog(context, appState, sub),
                              ),
                              if (appState.canDeleteTaskInActiveMeeting(sub))
                                IconButton(
                                  tooltip: 'Delete Subtask Added in This Meeting',
                                  visualDensity: VisualDensity.compact,
                                  icon: const Icon(Icons.delete_outline, size: 16, color: InstitutionalTheme.statusEliminated),
                                  onPressed: () => _confirmDeleteActiveTask(context, appState, sub),
                                ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Wrap(
                            spacing: 12,
                            runSpacing: 3,
                            children: [
                              Text('Assigned: $subAssigned', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: InstitutionalTheme.textDark)),
                              Text('Initiated: $subInit', style: const TextStyle(fontSize: 11, color: InstitutionalTheme.textMuted)),
                              Text('Deadline: $subDeadline', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: InstitutionalTheme.primaryNavy)),
                            ],
                          ),
                          if (sub.description.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 3),
                              child: Text(sub.description, style: const TextStyle(fontSize: 11, color: InstitutionalTheme.textBody)),
                            ),
                          if (addedInThisMeetingForCarried || sub.note.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 3),
                              child: Text(
                                addedInThisMeetingForCarried
                                    ? 'Note: [New subtask added in this meeting for past task "${task.title}"] ${sub.note}'
                                    : 'Note: ${sub.note}',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontStyle: FontStyle.italic,
                                  color: addedInThisMeetingForCarried ? const Color(0xFF92400E) : InstitutionalTheme.textMuted,
                                ),
                              ),
                            ),
                        ],
                      ),
                    );
                  }),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildStateTransfersList(BuildContext context, List<ActivityLog> logs) {
    if (logs.isEmpty) {
      return const Center(
        child: Text(
          'No state transfers recorded during this session.',
          style: TextStyle(color: Colors.grey),
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: logs.length,
      itemBuilder: (context, index) {
        final log = logs[index];
        final timeStr = DateFormat('HH:mm:ss').format(log.timestamp);

        return Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.white,
            border: Border.all(color: InstitutionalTheme.borderLedger),
            borderRadius: BorderRadius.circular(2),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: InstitutionalTheme.creamSurface,
                  border: Border.all(color: InstitutionalTheme.borderLedger),
                  borderRadius: BorderRadius.circular(2),
                ),
                child: Text(timeStr, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: InstitutionalTheme.primaryNavy)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      log.taskTitle,
                      style: const TextStyle(fontFamily: 'serif', fontWeight: FontWeight.w700, fontSize: 13, color: InstitutionalTheme.primaryNavy),
                    ),
                    const SizedBox(height: 5),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        StatusChip(status: log.oldState, isCompact: true),
                        const Icon(Icons.arrow_forward, size: 14, color: InstitutionalTheme.textMuted),
                        StatusChip(status: log.newState, isCompact: true),
                        Text('Recorded by: ${log.userName}', style: const TextStyle(fontSize: 11, color: InstitutionalTheme.textMuted)),
                      ],
                    ),
                    if (log.isOverride) ...[
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        color: InstitutionalTheme.bgOverride,
                        child: Text(
                          'COMPLETED BY OVERRIDE: ${log.overrideReason ?? ""}',
                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: InstitutionalTheme.statusOverride),
                        ),
                      ),
                    ],
                    if (log.note.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text('Remarks: ${log.note}', style: const TextStyle(fontSize: 11.5, color: InstitutionalTheme.textBody)),
                    ],
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildDeadlineChangesList(BuildContext context, List<ActivityLog> logs) {
    if (logs.isEmpty) {
      return const Center(
        child: Text(
          'No deadline changes recorded during this session.',
          style: TextStyle(color: Colors.grey),
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: logs.length,
      itemBuilder: (context, index) {
        final log = logs[index];
        final timeStr = DateFormat('HH:mm:ss').format(log.timestamp);
        final updatedDeadline = log.oldState == 'DEADLINE'
            ? log.newState
            : log.note.replaceFirst('Deadline adjusted to:', '').trim();

        return Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFFFFFBEB),
            border: Border.all(color: const Color(0xFFD97706).withOpacity(0.7)),
            borderRadius: BorderRadius.circular(2),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: const Color(0xFFFEF3C7),
                  border: Border.all(color: const Color(0xFFD97706)),
                  borderRadius: BorderRadius.circular(2),
                ),
                child: Text(timeStr, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF92400E))),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      log.taskTitle,
                      style: const TextStyle(fontFamily: 'serif', fontWeight: FontWeight.w700, fontSize: 13, color: InstitutionalTheme.primaryNavy),
                    ),
                    const SizedBox(height: 5),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            border: Border.all(color: const Color(0xFFD97706)),
                            borderRadius: BorderRadius.circular(2),
                          ),
                          child: Text(
                            'UPDATED DEADLINE: $updatedDeadline',
                            style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFF92400E)),
                          ),
                        ),
                        Text('Recorded by: ${log.userName}', style: const TextStyle(fontSize: 11, color: InstitutionalTheme.textMuted)),
                      ],
                    ),
                    if (log.note.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(log.note, style: const TextStyle(fontSize: 11.5, color: InstitutionalTheme.textBody)),
                    ],
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _showExportMeetingDialog({
    required BuildContext context,
    required AppState appState,
    required Meeting meeting,
    required List<TaskItem> newMainTasks,
    required List<TaskItem> newSubtasksForPast,
    required List<TaskItem> carriedMainTasks,
    required List<ActivityLog> stateTransferLogs,
    required List<ActivityLog> deadlineChangeLogs,
    required List<Member> members,
  }) {
    final expandedNewTasks = appState.expandMainTasksWithSubtasks(newMainTasks);
    final expandedCarriedTasks = appState.expandMainTasksWithSubtasks(carriedMainTasks);
    final allTasks = appState.tasks;

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: InstitutionalTheme.creamBackground,
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: InstitutionalTheme.creamSurface,
                border: Border.all(color: InstitutionalTheme.goldAccent),
                borderRadius: BorderRadius.circular(2),
              ),
              child: const Icon(Icons.download, color: InstitutionalTheme.goldDark, size: 20),
            ),
            const SizedBox(width: 10),
            const Flexible(
              child: Text(
                'EXPORT MEETING PROCEEDINGS',
                style: TextStyle(fontFamily: 'serif', fontSize: 15.5, color: InstitutionalTheme.primaryNavy),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Proceedings include Main Tasks & Subtasks with full details across Section A (New Tasks & Highlighted Past-Task Subtasks), Section B (Carried Forward), Section C (State Transfers), and Section D (Deadline Changes):',
              style: TextStyle(fontSize: 12),
            ),
            const SizedBox(height: 16),
            Material(
              color: Colors.white,
              child: ListTile(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(2), side: const BorderSide(color: InstitutionalTheme.borderLedger)),
                leading: const Icon(Icons.table_chart, color: Color(0xFF16A34A)),
                title: const Text('Export to Microsoft Excel (.xlsx)', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                subtitle: const Text('Multi-tab workbook with Main Task & Subtask columns and all 4 sections', style: TextStyle(fontSize: 11)),
                onTap: () async {
                  Navigator.of(ctx).pop();
                  try {
                    final path = await ExportService.exportMeetingToExcel(
                      meeting: meeting,
                      newTasks: expandedNewTasks,
                      newSubtasksForPastTasks: newSubtasksForPast,
                      carriedTasks: expandedCarriedTasks,
                      workDoneLogs: stateTransferLogs,
                      deadlineChangeLogs: deadlineChangeLogs,
                      allTasks: allTasks,
                      members: members,
                    );
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('Meeting proceedings successfully exported to Excel!\nFile: $path'),
                          backgroundColor: const Color(0xFF16A34A),
                        ),
                      );
                    }
                  } catch (e) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Excel export error: $e'), backgroundColor: Colors.red),
                      );
                    }
                  }
                },
              ),
            ),
            const SizedBox(height: 10),
            Material(
              color: Colors.white,
              child: ListTile(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(2), side: const BorderSide(color: InstitutionalTheme.borderLedger)),
                leading: const Icon(Icons.picture_as_pdf, color: Color(0xFFDC2626)),
                title: const Text('Export to Formal PDF Document (.pdf)', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                subtitle: const Text('Print-ready formal institutional proceedings with all 4 sections', style: TextStyle(fontSize: 11)),
                onTap: () async {
                  Navigator.of(ctx).pop();
                  try {
                    await ExportService.exportMeetingToPdf(
                      meeting: meeting,
                      newTasks: expandedNewTasks,
                      newSubtasksForPastTasks: newSubtasksForPast,
                      carriedTasks: expandedCarriedTasks,
                      workDoneLogs: stateTransferLogs,
                      deadlineChangeLogs: deadlineChangeLogs,
                      allTasks: allTasks,
                      members: members,
                      settings: context.read<AppState>().settings,
                    );
                  } catch (e) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('PDF export error: $e'), backgroundColor: Colors.red),
                      );
                    }
                  }
                },
              ),
            ),
          ],
        ),
        actions: [
          OutlinedButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('CANCEL')),
        ],
      ),
    );
  }

  void _confirmDeleteActiveTask(BuildContext context, AppState appState, TaskItem item) {
    if (!appState.canDeleteTaskInActiveMeeting(item)) return;
    final kind = item.isMainTask ? 'Main Task' : 'Subtask';
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: InstitutionalTheme.creamCard,
        title: Text(
          'DELETE NEWLY ADDED ${kind.toUpperCase()}?',
          style: const TextStyle(fontFamily: 'serif', fontSize: 15, fontWeight: FontWeight.bold, color: InstitutionalTheme.statusEliminated),
        ),
        content: Text(
          item.isMainTask
              ? 'Remove "${item.title}" (and any subtasks added under it) from this active meeting? Past meeting tasks remain unaffected.'
              : 'Remove subtask "${item.title}" added during this active meeting?',
          style: const TextStyle(fontSize: 12.5, color: InstitutionalTheme.textBody),
        ),
        actions: [
          OutlinedButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('CANCEL')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: InstitutionalTheme.statusEliminated, foregroundColor: Colors.white),
            onPressed: () {
              Navigator.of(ctx).pop();
              final err = appState.deleteTaskInActiveMeeting(item.id);
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(err ?? '$kind "${item.title}" removed from active meeting.'),
                    backgroundColor: err == null ? InstitutionalTheme.statusCompleted : InstitutionalTheme.statusEliminated,
                  ),
                );
              }
            },
            child: const Text('DELETE'),
          ),
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../theme/institutional_theme.dart';
import '../state/app_state.dart';
import '../widgets/status_chip.dart';
import 'meeting_detail_screen.dart';

class PastMeetingsScreen extends StatefulWidget {
  const PastMeetingsScreen({super.key});

  @override
  State<PastMeetingsScreen> createState() => _PastMeetingsScreenState();
}

class _PastMeetingsScreenState extends State<PastMeetingsScreen> {
  String _trackFilter = 'ALL'; // 'ALL', 'M', 'P'

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppState>();
    final meetings = appState.meetings.where((m) {
      if (_trackFilter == 'M') return m.isManagementMeeting;
      if (_trackFilter == 'P') return m.isPrincipalMeeting;
      return true;
    }).toList();

    return Container(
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
                final isCompact = constraints.maxWidth < 620;
                final headerInfo = Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'ARCHIVE OF PAST INSTITUTIONAL SESSIONS',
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
                      'Preserved Proceedings, Minutes and Work-Done Registers (${meetings.length} Sessions on Record)',
                      style: const TextStyle(fontSize: 12, color: InstitutionalTheme.textMuted),
                    ),
                  ],
                );
                final deleteBtn = (appState.isAdmin && appState.lastMeeting != null)
                    ? OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: InstitutionalTheme.statusEliminated,
                          side: const BorderSide(color: InstitutionalTheme.statusEliminated),
                        ),
                        onPressed: () => _confirmDeleteLastMeeting(context, appState),
                        icon: const Icon(Icons.delete_outline, size: 16),
                        label: const Text('DELETE LAST MEETING'),
                      )
                    : null;

                if (isCompact) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      headerInfo,
                      if (deleteBtn != null) ...[
                        const SizedBox(height: 10),
                        deleteBtn,
                      ],
                    ],
                  );
                }

                return Row(
                  children: [
                    Expanded(child: headerInfo),
                    if (deleteBtn != null) ...[
                      const SizedBox(width: 12),
                      deleteBtn,
                    ],
                  ],
                );
              },
            ),
          ),

          // Track Filter Bar: ALL / Management (M) / Principal (P)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
            color: Colors.white,
            child: Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final opt in [
                  ('ALL', 'All Meetings'),
                  ('M', 'M — Management Meetings'),
                  ('P', 'P — Principal Meetings'),
                ])
                  ChoiceChip(
                    label: Text(opt.$2),
                    selected: _trackFilter == opt.$1,
                    selectedColor: InstitutionalTheme.primaryNavy,
                    labelStyle: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.bold,
                      color: _trackFilter == opt.$1 ? Colors.white : InstitutionalTheme.textDark,
                    ),
                    onSelected: (_) => setState(() => _trackFilter = opt.$1),
                  ),
              ],
            ),
          ),
          const Divider(height: 1),

          // Meetings List
          Expanded(
            child: meetings.isEmpty
                ? const Center(child: Text('No past meetings recorded in institutional archive.'))
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                    itemCount: meetings.length,
                    itemBuilder: (context, index) {
                      final meeting = meetings[index];
                      final isCurrentActive = appState.activeMeeting?.id == meeting.id;
                      final isLastMeeting = appState.lastMeeting?.id == meeting.id;
                      final newTasks = appState.getNewTasksForMeeting(targetMeeting: meeting);
                      final newSubtasksForPast = appState.getOrphanNewSubtasksForPastTasks(targetMeeting: meeting);
                      final carriedTasks = appState.getCarriedForwardTasks(targetMeeting: meeting);
                      final workDoneLogs = appState.getStateTransfersForMeeting(meeting.id);
                      final deadlineLogs = appState.getDeadlineChangesForMeeting(meeting.id);

                      return Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          border: Border.all(
                            color: isCurrentActive ? InstitutionalTheme.goldAccent : InstitutionalTheme.borderLedger,
                            width: isCurrentActive ? 1.5 : 1.0,
                          ),
                          borderRadius: BorderRadius.circular(3),
                        ),
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            final isCompact = constraints.maxWidth < 620;
                            final infoColumn = Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 4,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    TrackBadge(trackCode: meeting.trackCode),
                                    Text(
                                      meeting.title.isNotEmpty ? meeting.title : 'Institutional Session',
                                      style: TextStyle(
                                        fontFamily: 'serif',
                                        fontSize: 15,
                                        fontWeight: FontWeight.w700,
                                        color: InstitutionalTheme.primaryNavy,
                                      ),
                                    ),
                                    if (isCurrentActive)
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                        decoration: BoxDecoration(color: InstitutionalTheme.statusCompleted, borderRadius: BorderRadius.circular(2)),
                                        child: const Text('ACTIVE', style: TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.bold)),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  meeting.notes.isNotEmpty ? meeting.notes : 'Session minutes preserved in institutional repository.',
                                  style: const TextStyle(fontSize: 12.5, color: InstitutionalTheme.textBody),
                                ),
                                const SizedBox(height: 10),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 6,
                                  children: [
                                    _badge('${newTasks.length} New Tasks', InstitutionalTheme.primaryNavy),
                                    if (newSubtasksForPast.isNotEmpty)
                                      _badge('${newSubtasksForPast.length} Past-Task Subtasks', const Color(0xFFB45309)),
                                    _badge('${carriedTasks.length} Carried Tasks', InstitutionalTheme.goldDark),
                                    _badge('${workDoneLogs.length} State Transfers', const Color(0xFF0F766E)),
                                    if (deadlineLogs.isNotEmpty)
                                      _badge('${deadlineLogs.length} Deadline Changes', const Color(0xFF92400E)),
                                  ],
                                ),
                              ],
                            );

                            final actionButtons = Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                if (appState.isAdmin && isLastMeeting)
                                  IconButton(
                                    tooltip: 'Delete Last Meeting (Admin Only)',
                                    onPressed: () => _confirmDeleteLastMeeting(context, appState),
                                    icon: const Icon(Icons.delete_outline, color: InstitutionalTheme.statusEliminated),
                                  ),
                                ElevatedButton.icon(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: InstitutionalTheme.primaryNavy,
                                    foregroundColor: Colors.white,
                                  ),
                                  onPressed: () {
                                    Navigator.of(context).push(
                                      MaterialPageRoute(
                                        builder: (ctx) => MeetingDetailScreen(meeting: meeting),
                                      ),
                                    );
                                  },
                                  icon: const Icon(Icons.arrow_forward, size: 16),
                                  label: const Text('OPEN PROCEEDINGS'),
                                ),
                              ],
                            );

                            if (isCompact) {
                              return Padding(
                                padding: const EdgeInsets.all(16),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                      decoration: BoxDecoration(
                                        color: InstitutionalTheme.creamSurface,
                                        border: Border.all(color: InstitutionalTheme.borderLedger),
                                        borderRadius: BorderRadius.circular(2),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(Icons.calendar_today, size: 13, color: InstitutionalTheme.goldDark),
                                          const SizedBox(width: 6),
                                          Text(
                                            '${DateFormat('MMM d, yyyy').format(meeting.meetingDate).toUpperCase()} • ${DateFormat('EEEE').format(meeting.meetingDate)}',
                                            style: TextStyle(
                                              fontFamily: 'serif',
                                              fontSize: 12,
                                              fontWeight: FontWeight.w700,
                                              color: InstitutionalTheme.primaryNavy,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    infoColumn,
                                    const SizedBox(height: 14),
                                    Align(
                                      alignment: Alignment.centerRight,
                                      child: actionButtons,
                                    ),
                                  ],
                                ),
                              );
                            }

                            return Padding(
                              padding: const EdgeInsets.all(18),
                              child: Row(
                                children: [
                                  Container(
                                    width: 100,
                                    padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
                                    decoration: BoxDecoration(
                                      color: InstitutionalTheme.creamSurface,
                                      border: Border.all(color: InstitutionalTheme.borderLedger),
                                      borderRadius: BorderRadius.circular(2),
                                    ),
                                    child: Column(
                                      children: [
                                        Text(
                                          DateFormat('yyyy').format(meeting.meetingDate),
                                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: InstitutionalTheme.goldDark),
                                        ),
                                        Text(
                                          DateFormat('MMM d').format(meeting.meetingDate).toUpperCase(),
                                          style: TextStyle(fontFamily: 'serif', fontSize: 16, fontWeight: FontWeight.w800, color: InstitutionalTheme.primaryNavy),
                                        ),
                                        Text(
                                          DateFormat('EEEE').format(meeting.meetingDate),
                                          style: const TextStyle(fontSize: 10, color: InstitutionalTheme.textMuted),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 18),
                                  Expanded(child: infoColumn),
                                  const SizedBox(width: 16),
                                  actionButtons,
                                ],
                              ),
                            );
                          },
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  void _confirmDeleteLastMeeting(BuildContext context, AppState appState) {
    final target = appState.lastMeeting;
    if (!appState.isAdmin || target == null) return;
    final confirmController = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final isMatched = confirmController.text.trim().toLowerCase() == 'delete last meeting';
          return AlertDialog(
            backgroundColor: InstitutionalTheme.creamCard,
            title: const Text(
              'DELETE LAST MEETING (ADMIN ONLY)',
              style: TextStyle(fontFamily: 'serif', fontSize: 15, color: InstitutionalTheme.statusEliminated, fontWeight: FontWeight.bold),
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Delete "${target.title.isNotEmpty ? target.title : 'Latest Meeting'}" and all tasks/activity logs created in it?\n\nAll members and earlier meetings remain untouched.',
                  style: const TextStyle(fontSize: 12.5, color: InstitutionalTheme.textBody),
                ),
                const SizedBox(height: 14),
                const Text(
                  'Type "delete last meeting" below to confirm:',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: InstitutionalTheme.statusEliminated),
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: confirmController,
                  autofocus: true,
                  onChanged: (_) => setDialogState(() {}),
                  decoration: const InputDecoration(
                    hintText: 'delete last meeting',
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                  ),
                ),
              ],
            ),
            actions: [
              OutlinedButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('CANCEL')),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: InstitutionalTheme.statusEliminated,
                  foregroundColor: Colors.white,
                ),
                onPressed: isMatched
                    ? () async {
                        Navigator.of(ctx).pop();
                        final err = await appState.deleteLastMeeting();
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(err ?? 'Last meeting removed.'),
                              backgroundColor: err == null ? InstitutionalTheme.statusCompleted : InstitutionalTheme.primaryNavy,
                            ),
                          );
                        }
                      }
                    : null,
                child: const Text('DELETE LAST MEETING'),
              ),
            ],
          );
        },
      ),
    ).then((_) => confirmController.dispose());
  }

  Widget _badge(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withOpacity(0.08),
        border: Border.all(color: color.withOpacity(0.4)),
        borderRadius: BorderRadius.circular(2),
      ),
      child: Text(
        label,
        style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w600),
      ),
    );
  }
}

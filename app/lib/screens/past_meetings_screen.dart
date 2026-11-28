import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../theme/institutional_theme.dart';
import '../state/app_state.dart';
import 'meeting_detail_screen.dart';

class PastMeetingsScreen extends StatelessWidget {
  const PastMeetingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppState>();
    final meetings = appState.meetings;

    return Container(
      color: InstitutionalTheme.creamBackground,
      child: Column(
        children: [
          // Header Ribbon
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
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
                      const Text(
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
                  ),
                ),
                if (appState.isAdmin && appState.lastMeeting != null) ...[
                  const SizedBox(width: 12),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: InstitutionalTheme.statusEliminated,
                      side: const BorderSide(color: InstitutionalTheme.statusEliminated),
                    ),
                    onPressed: () => _confirmDeleteLastMeeting(context, appState),
                    icon: const Icon(Icons.delete_outline, size: 16),
                    label: const Text('DELETE LAST MEETING'),
                  ),
                ],
              ],
            ),
          ),

          // Meetings List
          Expanded(
            child: meetings.isEmpty
                ? const Center(child: Text('No past meetings recorded in institutional archive.'))
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                    itemCount: meetings.length,
                    itemBuilder: (context, index) {
                      final meeting = meetings[index];
                      final isCurrentActive = appState.activeMeeting?.id == meeting.id;
                      final isLastMeeting = appState.lastMeeting?.id == meeting.id;
                      final newTasks = appState.getNewTasksForMeeting(targetMeeting: meeting);
                      final carriedTasks = appState.getCarriedForwardTasks(targetMeeting: meeting);
                      final workDoneLogs = appState.getWorkDoneForMeeting(meeting.id);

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
                        child: Padding(
                          padding: const EdgeInsets.all(18),
                          child: Row(
                            children: [
                              // Date Stamp Box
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
                                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: InstitutionalTheme.goldDark),
                                    ),
                                    Text(
                                      DateFormat('MMM d').format(meeting.meetingDate).toUpperCase(),
                                      style: const TextStyle(fontFamily: 'serif', fontSize: 16, fontWeight: FontWeight.w800, color: InstitutionalTheme.primaryNavy),
                                    ),
                                    Text(
                                      DateFormat('EEEE').format(meeting.meetingDate),
                                      style: const TextStyle(fontSize: 10, color: InstitutionalTheme.textMuted),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 18),

                              // Meeting Information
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
                                          meeting.title.isNotEmpty ? meeting.title : 'Institutional Session',
                                          style: const TextStyle(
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
                                    // Counts row
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 6,
                                      children: [
                                        _badge('${newTasks.length} New Tasks', InstitutionalTheme.primaryNavy),
                                        _badge('${carriedTasks.length} Carried Tasks', InstitutionalTheme.goldDark),
                                        _badge('${workDoneLogs.length} Actions Logged', const Color(0xFF0F766E)),
                                      ],
                                    ),
                                  ],
                                ),
                              ),

                              const SizedBox(width: 16),

                              // Actions Column
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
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
                              ),
                            ],
                          ),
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
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: InstitutionalTheme.creamCard,
        title: const Text(
          'DELETE LAST MEETING (ADMIN ONLY)',
          style: TextStyle(fontFamily: 'serif', fontSize: 15, color: InstitutionalTheme.statusEliminated, fontWeight: FontWeight.bold),
        ),
        content: Text(
          'Delete "${target.title.isNotEmpty ? target.title : 'Latest Meeting'}" and all tasks/activity logs created in it?\n\nAll members and earlier meetings remain untouched.',
          style: const TextStyle(fontSize: 12.5, color: InstitutionalTheme.textBody),
        ),
        actions: [
          OutlinedButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('CANCEL')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: InstitutionalTheme.statusEliminated, foregroundColor: Colors.white),
            onPressed: () async {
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
            },
            child: const Text('DELETE LAST MEETING'),
          ),
        ],
      ),
    );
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

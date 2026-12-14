import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../theme/institutional_theme.dart';
import '../state/app_state.dart';
import '../models/meeting_model.dart';

class StartMeetingScreen extends StatefulWidget {
  const StartMeetingScreen({super.key});

  @override
  State<StartMeetingScreen> createState() => _StartMeetingScreenState();
}

class _StartMeetingScreenState extends State<StartMeetingScreen> {
  DateTime _selectedDate = DateTime.now();
  String _meetingType = Meeting.typeManagement;
  final _titleController = TextEditingController();
  final _notesController = TextEditingController();
  final Set<String> _selectedAttendeeIds = {};

  @override
  void initState() {
    super.initState();
    // Default to eligible active members for Management Meeting
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final eligible = context.read<AppState>().getMembersForMeetingType(_meetingType);
      setState(() {
        _selectedAttendeeIds
          ..clear()
          ..addAll(eligible.map((m) => m.id));
      });
    });
  }

  void _selectMeetingType(AppState appState, String type) {
    if (_meetingType == type) return;
    final eligible = appState.getMembersForMeetingType(type);
    setState(() {
      _meetingType = type;
      _selectedAttendeeIds
        ..clear()
        ..addAll(eligible.map((m) => m.id));
    });
  }

  @override
  void dispose() {
    _titleController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _pickDate(BuildContext context) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: ColorScheme.light(
              primary: InstitutionalTheme.primaryNavy,
              onPrimary: Colors.white,
              surface: InstitutionalTheme.creamCard,
              onSurface: InstitutionalTheme.textDark,
            ),
          ),
          child: child!,
        );
      },
    );
    if (picked != null) {
      setState(() {
        _selectedDate = picked;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppState>();
    final members = appState.getMembersForMeetingType(_meetingType);
    final dateFormat = DateFormat('EEEE, MMMM d, yyyy');

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
      child: Center(
        child: Container(
          constraints: const BoxConstraints(maxWidth: 780),
          decoration: BoxDecoration(
            color: InstitutionalTheme.creamCard,
            border: Border.all(color: InstitutionalTheme.borderLedger, width: 1.5),
            borderRadius: BorderRadius.circular(4),
            boxShadow: const [
              BoxShadow(
                color: Color(0x0D000000),
                blurRadius: 8,
                offset: Offset(0, 2),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Institutional Header Ribbon
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
                decoration: BoxDecoration(
                  color: InstitutionalTheme.primaryNavy,
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(3),
                    topRight: Radius.circular(3),
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: const Color(0x33B8923A),
                        border: Border.all(color: InstitutionalTheme.goldAccent, width: 1),
                        borderRadius: BorderRadius.circular(2),
                      ),
                      child: Icon(Icons.event_note, color: InstitutionalTheme.goldAccent, size: 24),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'CONVENE FORMAL INSTITUTIONAL SESSION',
                            style: TextStyle(
                              fontFamily: 'serif',
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.8,
                              color: InstitutionalTheme.creamBackground,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Official Record of Meeting Proceedings and Docket Management',
                            style: TextStyle(
                              fontSize: 12,
                              color: InstitutionalTheme.goldLight,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // MEETING TYPE SELECTOR: Management Meeting (M) vs Meeting with Principal (P)
                    Text(
                      'MEETING TYPE (MANAGEMENT OR WITH PRINCIPAL)',
                      style: TextStyle(
                        fontFamily: 'serif',
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.8,
                        color: InstitutionalTheme.primaryNavy,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Management Meetings carry forward only Management past tasks; Principal Meetings carry forward only Principal past tasks.',
                      style: TextStyle(fontSize: 12, color: InstitutionalTheme.textMuted),
                    ),
                    const SizedBox(height: 10),
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final isNarrow = constraints.maxWidth < 520;
                        final mgmtCard = _buildMeetingTypeOption(
                          code: 'M',
                          title: 'Management Meeting',
                          subtitle: 'Management Members only',
                          isSelected: _meetingType == Meeting.typeManagement,
                          onTap: () => _selectMeetingType(appState, Meeting.typeManagement),
                        );
                        final principalCard = _buildMeetingTypeOption(
                          code: 'P',
                          title: 'Meeting with Principal',
                          subtitle: 'Management Members + Principal',
                          isSelected: _meetingType == Meeting.typePrincipal,
                          onTap: () => _selectMeetingType(appState, Meeting.typePrincipal),
                        );
                        if (isNarrow) {
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              mgmtCard,
                              const SizedBox(height: 10),
                              principalCard,
                            ],
                          );
                        }
                        return Row(
                          children: [
                            Expanded(child: mgmtCard),
                            const SizedBox(width: 12),
                            Expanded(child: principalCard),
                          ],
                        );
                      },
                    ),

                    const SizedBox(height: 24),
                    const Divider(),
                    const SizedBox(height: 20),

                    // REQUIREMENT 1: "select the meeting date first (title and attendees optional)"
                    Text(
                      'STEP 1: MANDATORY MEETING DATE SELECTION',
                      style: TextStyle(
                        fontFamily: 'serif',
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.8,
                        color: InstitutionalTheme.primaryNavy,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'All carried-forward items from earlier sessions will be anchored to this date.',
                      style: TextStyle(fontSize: 12, color: InstitutionalTheme.textMuted),
                    ),
                    const SizedBox(height: 10),
                    InkWell(
                      onTap: () => _pickDate(context),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
                        decoration: BoxDecoration(
                          color: InstitutionalTheme.creamSurface,
                          border: Border.all(color: InstitutionalTheme.goldAccent, width: 1.5),
                          borderRadius: BorderRadius.circular(3),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.calendar_month, color: InstitutionalTheme.primaryNavy, size: 24),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'SELECTED CONVOCATION DATE',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 0.8,
                                      color: InstitutionalTheme.primaryNavy,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    dateFormat.format(_selectedDate),
                                    style: TextStyle(
                                      fontFamily: 'serif',
                                      fontSize: 17,
                                      fontWeight: FontWeight.w700,
                                      color: InstitutionalTheme.primaryNavy,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                              decoration: BoxDecoration(
                                color: InstitutionalTheme.primaryNavy,
                                borderRadius: BorderRadius.circular(2),
                              ),
                              child: const Text(
                                'CHANGE DATE',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.5,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                    const SizedBox(height: 28),
                    const Divider(),
                    const SizedBox(height: 24),

                    // STEP 2: Optional Title
                    Text(
                      'STEP 2: SESSION TITLE (OPTIONAL)',
                      style: TextStyle(
                        fontFamily: 'serif',
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.8,
                        color: InstitutionalTheme.primaryNavy,
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _titleController,
                      style: const TextStyle(fontSize: 14),
                      decoration: InputDecoration(
                        hintText: 'e.g. Regular Session of the Executive Committee, Annual Statutory Review...',
                        prefixIcon: Icon(Icons.edit_note, color: InstitutionalTheme.primaryNavy),
                      ),
                    ),

                    const SizedBox(height: 28),
                    const Divider(),
                    const SizedBox(height: 24),

                    // STEP 3: Optional Attendees
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        Text(
                          'STEP 3: ATTENDING MEMBERS (OPTIONAL)',
                          style: TextStyle(
                            fontFamily: 'serif',
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.8,
                            color: InstitutionalTheme.primaryNavy,
                          ),
                        ),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            TextButton(
                              onPressed: () {
                                setState(() {
                                  _selectedAttendeeIds.addAll(members.map((m) => m.id));
                                });
                              },
                              child: const Text('SELECT ALL', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                            ),
                            TextButton(
                              onPressed: () {
                                setState(() {
                                  _selectedAttendeeIds.clear();
                                });
                              },
                              child: const Text('CLEAR', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        border: Border.all(color: InstitutionalTheme.borderLedger),
                        borderRadius: BorderRadius.circular(3),
                      ),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: members.map((member) {
                          final isSelected = _selectedAttendeeIds.contains(member.id);
                          return FilterChip(
                            label: Text('${member.name} (${member.designation})'),
                            selected: isSelected,
                            selectedColor: const Color(0x33B8923A),
                            checkmarkColor: InstitutionalTheme.primaryNavy,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(2),
                              side: BorderSide(
                                color: isSelected ? InstitutionalTheme.goldAccent : InstitutionalTheme.borderLedger,
                              ),
                            ),
                            labelStyle: TextStyle(
                              color: isSelected ? InstitutionalTheme.primaryNavy : InstitutionalTheme.textDark,
                              fontSize: 12,
                              fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                            ),
                            onSelected: (selected) {
                              setState(() {
                                if (selected) {
                                  _selectedAttendeeIds.add(member.id);
                                } else {
                                  _selectedAttendeeIds.remove(member.id);
                                }
                              });
                            },
                          );
                        }).toList(),
                      ),
                    ),

                    const SizedBox(height: 32),

                    // Action Button
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: InstitutionalTheme.primaryNavy,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 18),
                        ),
                        onPressed: () {
                          appState.startMeeting(
                            _selectedDate,
                            title: _titleController.text.trim(),
                            attendeeIds: _selectedAttendeeIds.toList(),
                            meetingType: _meetingType,
                          );
                        },
                        icon: Icon(Icons.gavel, color: InstitutionalTheme.goldAccent, size: 20),
                        label: const Text(
                          'CONVENE MEETING & OPEN DOCKET',
                          style: TextStyle(
                            fontFamily: 'serif',
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.0,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMeetingTypeOption({
    required String code,
    required String title,
    required String subtitle,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    final isPrincipal = code == 'P';
    final accent = isPrincipal ? const Color(0xFFB45309) : InstitutionalTheme.primaryNavy;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(3),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: isSelected
              ? (isPrincipal ? const Color(0xFFFFFBEB) : InstitutionalTheme.creamSurface)
              : Colors.white,
          border: Border.all(
            color: isSelected ? accent : InstitutionalTheme.borderLedger,
            width: isSelected ? 1.8 : 1,
          ),
          borderRadius: BorderRadius.circular(3),
        ),
        child: Row(
          children: [
            Container(
              width: 30,
              height: 30,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: isSelected ? accent : InstitutionalTheme.creamSurface,
                borderRadius: BorderRadius.circular(2),
                border: Border.all(color: accent),
              ),
              child: Text(
                code,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: isSelected ? Colors.white : accent,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontFamily: 'serif',
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: accent,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: const TextStyle(fontSize: 11, color: InstitutionalTheme.textMuted),
                  ),
                ],
              ),
            ),
            Icon(
              isSelected ? Icons.radio_button_checked : Icons.radio_button_off,
              color: isSelected ? accent : InstitutionalTheme.textMuted,
              size: 18,
            ),
          ],
        ),
      ),
    );
  }
}

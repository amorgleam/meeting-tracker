import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../theme/institutional_theme.dart';
import '../state/app_state.dart';
import '../widgets/status_chip.dart';
import '../models/task_model.dart';
import '../models/member_model.dart';
import '../services/export_service.dart';

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> with SingleTickerProviderStateMixin {
  int _selectedMonths = 1; // 1, 2, 3, 6, 12
  late TabController _tabController;
  String _selectedTrack = 'ALL'; // 'ALL', 'M', 'P'

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _tabController.addListener(() {
      if (!_tabController.indexIsChanging) {
        final next = _tabController.index == 0 ? 'ALL' : (_tabController.index == 1 ? 'M' : 'P');
        if (_selectedTrack != next) {
          setState(() => _selectedTrack = next);
        }
      }
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  String get _scopeLabel => _selectedTrack == 'M'
      ? 'M — MANAGEMENT MEETINGS'
      : (_selectedTrack == 'P' ? 'P — PRINCIPAL MEETINGS' : 'ALL MEETINGS (M + P)');

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppState>();
    final now = DateTime.now();
    final cutoffDate = DateTime(now.year, now.month - _selectedMonths, now.day);

    // Filter main tasks within period & selected report tab (ALL / M / P)
    final periodTasks = appState.getMainTasks(trackFilter: _selectedTrack).where((t) {
      return t.createdAt.isAfter(cutoffDate);
    }).toList();

    final pendingCount = periodTasks.where((t) => t.status == 'Pending').length;
    final inProgressCount = periodTasks.where((t) => t.status == 'In Progress').length;
    final completedCount = periodTasks.where((t) => t.status == 'Completed').length;
    final eliminatedCount = periodTasks.where((t) => t.status == 'Eliminated').length;
    final totalCount = periodTasks.length;

    final completionRate = totalCount > 0 ? ((completedCount / totalCount) * 100).toStringAsFixed(1) : '0.0';

    // Long pending tasks (> 14 days) scoped to selected tab
    final longPendingCutoff = now.subtract(const Duration(days: 14));
    final longPendingTasks = appState.pendingTasks.where((t) {
      if (!t.createdAt.isBefore(longPendingCutoff)) return false;
      if (_selectedTrack == 'ALL') return true;
      return appState.getTaskTrackCode(t) == _selectedTrack;
    }).toList();

    // Scoped tasks for Member Workload table
    final scopedAllTasks = appState.tasks.where((t) {
      if (t.isDeleted) return false;
      if (_selectedTrack == 'ALL') return true;
      return appState.getTaskTrackCode(t) == _selectedTrack;
    }).toList();

    final scopedMembers = appState.members.where((m) {
      final hasTasks = scopedAllTasks.any((t) => t.assignedMemberIds.contains(m.id));
      if (!m.isActive) return hasTasks;
      if (_selectedTrack == 'M' && AppState.isPrincipalMember(m)) return hasTasks;
      return true;
    }).toList();

    final isMobile = MediaQuery.of(context).size.width < 640;

    return SingleChildScrollView(
      padding: EdgeInsets.all(isMobile ? 14 : 24),
      child: Center(
        child: Container(
          constraints: const BoxConstraints(maxWidth: 960),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header
              Container(
                padding: EdgeInsets.symmetric(horizontal: isMobile ? 16 : 24, vertical: 18),
                decoration: BoxDecoration(
                  color: InstitutionalTheme.primaryNavy,
                  borderRadius: const BorderRadius.only(topLeft: Radius.circular(3), topRight: Radius.circular(3)),
                ),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final isCompact = constraints.maxWidth < 560;
                    final titleRow = Row(
                      children: [
                        Icon(Icons.assessment, color: InstitutionalTheme.goldAccent, size: 24),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'EXECUTIVE STATISTICAL & PROGRESS AUDIT REPORT',
                                style: TextStyle(
                                  fontFamily: 'serif',
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.8,
                                  color: InstitutionalTheme.creamBackground,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Institutional Performance Metrics, Member Workload and Docket Velocity',
                                style: TextStyle(fontSize: 11.5, color: InstitutionalTheme.goldLight),
                              ),
                            ],
                          ),
                        ),
                      ],
                    );

                    final exportButton = ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: InstitutionalTheme.goldAccent,
                        foregroundColor: InstitutionalTheme.primaryNavy,
                      ),
                      onPressed: () => _showExportReportDialog(
                        context: context,
                        months: _selectedMonths,
                        periodTasks: periodTasks,
                        longPendingTasks: longPendingTasks,
                        members: scopedMembers,
                        completionRate: completionRate,
                        scopeLabel: _scopeLabel,
                        trackCode: _selectedTrack,
                      ),
                      icon: const Icon(Icons.print, size: 16),
                      label: const Text('EXPORT REPORT', style: TextStyle(fontWeight: FontWeight.bold)),
                    );

                    if (isCompact) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          titleRow,
                          const SizedBox(height: 12),
                          exportButton,
                        ],
                      );
                    }

                    return Row(
                      children: [
                        Expanded(child: titleRow),
                        const SizedBox(width: 12),
                        exportButton,
                      ],
                    );
                  },
                ),
              ),

              Container(
                color: Colors.white,
                child: TabBar(
                  controller: _tabController,
                  isScrollable: isMobile,
                  labelColor: InstitutionalTheme.primaryNavy,
                  unselectedLabelColor: InstitutionalTheme.textMuted,
                  indicatorColor: InstitutionalTheme.goldAccent,
                  indicatorWeight: 3,
                  labelStyle: const TextStyle(fontFamily: 'serif', fontWeight: FontWeight.w700, fontSize: 12.5),
                  onTap: (idx) {
                    final next = idx == 0 ? 'ALL' : (idx == 1 ? 'M' : 'P');
                    setState(() => _selectedTrack = next);
                  },
                  tabs: const [
                    Tab(text: 'ALL REPORTS (M + P)'),
                    Tab(text: 'M — MANAGEMENT'),
                    Tab(text: 'P — PRINCIPAL'),
                  ],
                ),
              ),

              Container(
                padding: EdgeInsets.all(isMobile ? 16 : 24),
                decoration: BoxDecoration(
                  color: InstitutionalTheme.creamCard,
                  border: Border.all(color: InstitutionalTheme.borderLedger),
                  borderRadius: const BorderRadius.only(bottomLeft: Radius.circular(3), bottomRight: Radius.circular(3)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // PERIOD SELECTOR (Wraps cleanly on mobile)
                    Text(
                      'AUDIT TIMEFRAME:',
                      style: TextStyle(fontFamily: 'serif', fontSize: 13, fontWeight: FontWeight.w700, color: InstitutionalTheme.primaryNavy),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        {'months': 1, 'label': '1 Month (Monthly)'},
                        {'months': 2, 'label': '2 Months'},
                        {'months': 3, 'label': '3 Months (Quarterly)'},
                        {'months': 6, 'label': '6 Months (Biannual)'},
                        {'months': 12, 'label': '12 Months (Annual)'},
                      ].map((p) {
                        final isSelected = _selectedMonths == p['months'];
                        return ChoiceChip(
                          label: Text(p['label'] as String),
                          selected: isSelected,
                          selectedColor: InstitutionalTheme.primaryNavy,
                          labelStyle: TextStyle(
                            color: isSelected ? Colors.white : InstitutionalTheme.textDark,
                            fontSize: 11.5,
                            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                          ),
                          onSelected: (val) {
                            if (val) setState(() => _selectedMonths = p['months'] as int);
                          },
                        );
                      }).toList(),
                    ),

                    const SizedBox(height: 22),

                    // EXECUTIVE KPI CARDS (5 across on wide, clean 2-col grid on mobile)
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final items = [
                          ('TOTAL TASKS', '$totalCount', 'Introduced in period', InstitutionalTheme.primaryNavy),
                          ('COMPLETION RATE', '$completionRate%', '$completedCount of $totalCount completed', InstitutionalTheme.statusCompleted),
                          ('IN PROGRESS', '$inProgressCount', 'Active execution', InstitutionalTheme.statusInProgress),
                          ('PENDING DOCKET', '$pendingCount', 'Awaiting action', InstitutionalTheme.statusPending),
                          ('ELIMINATED', '$eliminatedCount', 'Cancelled / dropped', InstitutionalTheme.statusEliminated),
                        ];

                        if (constraints.maxWidth >= 700) {
                          return Row(
                            children: [
                              for (int i = 0; i < items.length; i++) ...[
                                if (i > 0) const SizedBox(width: 12),
                                Expanded(child: _buildKpiCard(items[i].$1, items[i].$2, items[i].$3, items[i].$4)),
                              ],
                            ],
                          );
                        }

                        final cardWidth = (constraints.maxWidth - 10) / 2;
                        return Wrap(
                          spacing: 10,
                          runSpacing: 10,
                          children: items
                              .map((it) => SizedBox(
                                    width: cardWidth,
                                    child: _buildKpiCard(it.$1, it.$2, it.$3, it.$4),
                                  ))
                              .toList(),
                        );
                      },
                    ),

                    const SizedBox(height: 26),
                    const Divider(),
                    const SizedBox(height: 18),

                    // MEMBER WORKLOAD REGISTER
                    Text(
                      'MEMBER WORKLOAD & PERFORMANCE LEDGER',
                      style: TextStyle(fontFamily: 'serif', fontSize: 14, fontWeight: FontWeight.w700, color: InstitutionalTheme.primaryNavy),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        border: Border.all(color: InstitutionalTheme.borderLedger),
                        borderRadius: BorderRadius.circular(2),
                      ),
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final minTableWidth = constraints.maxWidth < 600 ? 600.0 : constraints.maxWidth;
                          return SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: ConstrainedBox(
                              constraints: BoxConstraints(minWidth: minTableWidth, maxWidth: minTableWidth),
                              child: Table(
                                border: TableBorder.all(color: InstitutionalTheme.borderLedger, width: 1),
                                columnWidths: const {
                                  0: FlexColumnWidth(2.6),
                                  1: FlexColumnWidth(1.2),
                                  2: FlexColumnWidth(1.2),
                                  3: FlexColumnWidth(1.2),
                                  4: FlexColumnWidth(1.2),
                                },
                                children: [
                                  const TableRow(
                                    decoration: BoxDecoration(color: InstitutionalTheme.creamSurface),
                                    children: [
                                      _TableHeader('MEMBER / OFFICE'),
                                      _TableHeader('TOTAL ASSIGNED'),
                                      _TableHeader('COMPLETED'),
                                      _TableHeader('IN PROGRESS'),
                                      _TableHeader('PENDING'),
                                    ],
                                  ),
                                  ...scopedMembers.map((member) {
                                    final memberTasks = scopedAllTasks.where((t) => t.assignedMemberIds.contains(member.id)).toList();
                                    final mComp = memberTasks.where((t) => t.status == 'Completed').length;
                                    final mProg = memberTasks.where((t) => t.status == 'In Progress').length;
                                    final mPend = memberTasks.where((t) => t.status == 'Pending').length;
                                    final statusSuffix = member.isActive ? '' : ' [Past Member]';

                                    return TableRow(
                                      children: [
                                        _TableCell('${member.name} (${member.designation})$statusSuffix', isBold: true),
                                        _TableCell('${memberTasks.length}', align: TextAlign.center),
                                        _TableCell('$mComp', align: TextAlign.center, color: InstitutionalTheme.statusCompleted),
                                        _TableCell('$mProg', align: TextAlign.center, color: InstitutionalTheme.statusInProgress),
                                        _TableCell('$mPend', align: TextAlign.center, color: InstitutionalTheme.statusPending),
                                      ],
                                    );
                                  }),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),

                    const SizedBox(height: 26),
                    const Divider(),
                    const SizedBox(height: 18),

                    // LONG-PENDING TASKS REGISTER (> 14 DAYS)
                    Row(
                      children: [
                        const Icon(Icons.warning_amber_rounded, size: 20, color: InstitutionalTheme.statusPending),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'LONG-PENDING DOCKET ITEMS (> 14 DAYS UNRESOLVED) - ${longPendingTasks.length} ENTRIES',
                            style: TextStyle(fontFamily: 'serif', fontSize: 14, fontWeight: FontWeight.w700, color: InstitutionalTheme.primaryNavy),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    if (longPendingTasks.isEmpty)
                      const Text('No long-pending tasks currently overdue.', style: TextStyle(fontStyle: FontStyle.italic, color: Colors.grey))
                    else
                      Container(
                        decoration: BoxDecoration(
                          color: Colors.white,
                          border: Border.all(color: InstitutionalTheme.borderLedger),
                          borderRadius: BorderRadius.circular(2),
                        ),
                        child: ListView.separated(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: longPendingTasks.length,
                          separatorBuilder: (ctx, i) => const Divider(height: 1),
                          itemBuilder: (ctx, i) {
                            final task = longPendingTasks[i];
                            final daysPending = now.difference(task.createdAt).inDays;
                            final originStr = DateFormat('yyyy-MM-dd').format(task.originMeetingDate);

                            return Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                              child: LayoutBuilder(
                                builder: (context, constraints) {
                                  final badge = Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFFEF2F2),
                                      border: Border.all(color: const Color(0xFFFCA5A5)),
                                      borderRadius: BorderRadius.circular(2),
                                    ),
                                    child: Text(
                                      '$daysPending DAYS PENDING',
                                      style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: InstitutionalTheme.statusEliminated),
                                    ),
                                  );
                                  final titleBlock = Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Wrap(
                                        spacing: 6,
                                        runSpacing: 4,
                                        crossAxisAlignment: WrapCrossAlignment.center,
                                        children: [
                                          TrackBadge(trackCode: appState.getTaskTrackCode(task)),
                                          Text(task.title, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold, color: InstitutionalTheme.primaryNavy)),
                                        ],
                                      ),
                                      Text('Originated in session: $originStr', style: const TextStyle(fontSize: 11, color: InstitutionalTheme.textMuted)),
                                    ],
                                  );

                                  if (constraints.maxWidth < 520) {
                                    return Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                          children: [
                                            badge,
                                            StatusChip(status: task.status, isCompact: true),
                                          ],
                                        ),
                                        const SizedBox(height: 8),
                                        titleBlock,
                                      ],
                                    );
                                  }

                                  return Row(
                                    children: [
                                      badge,
                                      const SizedBox(width: 14),
                                      Expanded(child: titleBlock),
                                      StatusChip(status: task.status, isCompact: true),
                                    ],
                                  );
                                },
                              ),
                            );
                          },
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

  Widget _buildKpiCard(String label, String value, String subtitle, Color color) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: InstitutionalTheme.borderLedger),
        borderRadius: BorderRadius.circular(2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, letterSpacing: 0.6, color: InstitutionalTheme.textMuted)),
          const SizedBox(height: 6),
          Text(value, style: TextStyle(fontFamily: 'serif', fontSize: 22, fontWeight: FontWeight.w800, color: color)),
          const SizedBox(height: 4),
          Text(subtitle, style: const TextStyle(fontSize: 10.5, color: InstitutionalTheme.textBody)),
        ],
      ),
    );
  }

  void _showExportReportDialog({
    required BuildContext context,
    required int months,
    required List<TaskItem> periodTasks,
    required List<TaskItem> longPendingTasks,
    required List<Member> members,
    required String completionRate,
    required String scopeLabel,
    required String trackCode,
  }) {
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
              child: Icon(Icons.assessment, color: InstitutionalTheme.goldDark, size: 20),
            ),
            const SizedBox(width: 10),
            Text('EXPORT $months-MONTH AUDIT REPORT', style: TextStyle(fontFamily: 'serif', fontSize: 16, color: InstitutionalTheme.primaryNavy)),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Generate an executive audit package for the $months-month window (${periodTasks.length} tasks recorded, $completionRate% completion velocity):',
              style: const TextStyle(fontSize: 12.5),
            ),
            const SizedBox(height: 16),
            ListTile(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(2), side: const BorderSide(color: InstitutionalTheme.borderLedger)),
              leading: const Icon(Icons.table_chart, color: Color(0xFF16A34A)),
              title: const Text('Export to Microsoft Excel (.xlsx)', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
              subtitle: const Text('Metrics breakdown, Member Workload sheet & Dormant Tasks sheet', style: TextStyle(fontSize: 11)),
              onTap: () async {
                Navigator.of(ctx).pop();
                try {
                  final appState = context.read<AppState>();
                  final expandedPeriod = appState.expandMainTasksWithSubtasks(periodTasks);
                  final trackMap = {for (final t in expandedPeriod) t.id: appState.getTaskTrackCode(t)};
                  final path = await ExportService.exportReportToExcel(
                    months: months,
                    periodTasks: expandedPeriod,
                    allTasks: appState.tasks,
                    longPendingTasks: longPendingTasks,
                    members: members,
                    trackByTaskId: trackMap,
                    reportScope: scopeLabel,
                    completionRate: completionRate,
                  );
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('Executive Report successfully exported to Excel!\nFile: $path'),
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
            const SizedBox(height: 10),
            ListTile(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(2), side: const BorderSide(color: InstitutionalTheme.borderLedger)),
              leading: const Icon(Icons.picture_as_pdf, color: Color(0xFFDC2626)),
              title: const Text('Export to Formal PDF Document (.pdf)', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
              subtitle: const Text('Formal executive scorecard with summary metrics, member workload & audit flags', style: TextStyle(fontSize: 11)),
              onTap: () async {
                Navigator.of(ctx).pop();
                try {
                  final appState = context.read<AppState>();
                  final expandedPeriod = appState.expandMainTasksWithSubtasks(periodTasks);
                  final trackMap = {for (final t in expandedPeriod) t.id: appState.getTaskTrackCode(t)};
                  await ExportService.exportReportToPdf(
                    context: context,
                    months: months,
                    periodTasks: expandedPeriod,
                    allTasks: appState.tasks,
                    longPendingTasks: longPendingTasks,
                    members: members,
                    trackByTaskId: trackMap,
                    reportScope: scopeLabel,
                    completionRate: completionRate,
                    settings: appState.settings,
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
          ],
        ),
        actions: [
          OutlinedButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('CANCEL')),
        ],
      ),
    );
  }
}

class _TableHeader extends StatelessWidget {
  final String text;
  const _TableHeader(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Text(
        text,
        style: TextStyle(fontFamily: 'serif', fontSize: 11.5, fontWeight: FontWeight.bold, color: InstitutionalTheme.primaryNavy, letterSpacing: 0.5),
      ),
    );
  }
}

class _TableCell extends StatelessWidget {
  final String text;
  final bool isBold;
  final TextAlign align;
  final Color? color;

  const _TableCell(this.text, {this.isBold = false, this.align = TextAlign.left, this.color});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Text(
        text,
        textAlign: align,
        style: TextStyle(
          fontSize: 12,
          fontWeight: isBold ? FontWeight.w600 : FontWeight.normal,
          color: color ?? InstitutionalTheme.textDark,
        ),
      ),
    );
  }
}

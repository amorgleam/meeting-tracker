import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:excel/excel.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:file_saver/file_saver.dart';

import 'file_saver_helper_stub.dart' if (dart.library.io) 'file_saver_helper_io.dart';

import '../models/meeting_model.dart';
import '../models/task_model.dart';
import '../models/member_model.dart';
import '../models/activity_log_model.dart';
import '../models/app_settings_model.dart';
import '../state/app_state.dart';
import '../screens/pdf_preview_screen.dart';

class _ExportRowSpec {
  final TaskItem task;
  final String mainTaskTitle;
  final String subtaskTitle;
  final bool isMainRow;
  final bool isNewSubtaskForPastMainTask;
  final String formattedNote;

  const _ExportRowSpec({
    required this.task,
    required this.mainTaskTitle,
    required this.subtaskTitle,
    required this.isMainRow,
    this.isNewSubtaskForPastMainTask = false,
    required this.formattedNote,
  });
}

class ExportService {
  static final DateFormat _dateFormat = DateFormat('yyyy-MM-dd HH:mm');
  static final DateFormat _dateOnlyFormat = DateFormat('yyyy-MM-dd');

  static String formatMeetingExportBaseName(Meeting meeting) {
    final d = meeting.meetingDate;
    return 'Noon Meeting ${d.year}.${d.month}.${d.day}';
  }

  static String _formatAssignees(List<String> ids, List<Member> members) {
    final names = ids
        .map((id) => members.where((m) => m.id == id).firstOrNull?.name ?? id)
        .where((n) => n.trim().isNotEmpty)
        .toList();
    return names.isNotEmpty ? names.join(', ') : 'Unassigned';
  }

  static String _formatDeadlineStatus(TaskItem task) {
    if (task.deadline == null) return 'No Deadline';
    if (task.isOverdue) return 'OVERDUE (${-task.daysUntilDeadline!}d)';
    if (task.isDueToday) return 'DUE TODAY';
    return 'Due in ${task.daysUntilDeadline}d';
  }

  static String _pdfSafe(String text) {
    if (text.isEmpty) return text;
    return text
        .replaceAll('\u2014', '-') // em-dash
        .replaceAll('\u2013', '-') // en-dash
        .replaceAll('\u21B3', '')  // downwards arrow with tip rightwards
        .replaceAll('\u2192', '->') // rightwards arrow
        .replaceAll('\u2022', '*') // bullet
        .replaceAll('\u201C', '"')
        .replaceAll('\u201D', '"')
        .replaceAll('\u2018', "'")
        .replaceAll('\u2019', "'")
        .replaceAll('\u2026', '...');
  }

  static (String, String) _splitHierarchyTitle(ActivityLog log, List<TaskItem> allTasks) {
    final matched = allTasks.where((t) => t.id == log.taskId).firstOrNull;
    if (matched != null) {
      if (matched.isMainTask) {
        return (matched.title, '-');
      } else {
        final parent = allTasks.where((p) => p.id == matched.parentTaskId).firstOrNull;
        return (parent?.title ?? 'Main Task', matched.title);
      }
    }
    if (log.taskTitle.contains(' > ')) {
      final parts = log.taskTitle.split(' > ');
      return (parts.first.trim(), parts.sublist(1).join(' > ').trim());
    }
    return (log.taskTitle, '-');
  }

  /// Organizes any list of tasks so every Main Task is immediately followed by its Subtasks,
  /// and resolves Main Task & Subtask column labels cleanly.
  static List<_ExportRowSpec> _buildOrderedHierarchyRows(
    List<TaskItem> sourceTasks,
    List<TaskItem> allTasksPool,
  ) {
    final pool = <String, TaskItem>{
      for (final t in allTasksPool) t.id: t,
      for (final t in sourceTasks) t.id: t,
    };

    final mainTasks = sourceTasks.where((t) => t.isMainTask && !t.isDeleted).toList();
    final explicitSubIds = sourceTasks.where((t) => t.isSubtask && !t.isDeleted).map((t) => t.id).toSet();
    final includedIds = <String>{};
    final rows = <_ExportRowSpec>[];

    for (final main in mainTasks) {
      if (!includedIds.add(main.id)) continue;
      final mainNote = main.isOverridden && (main.overrideReason?.isNotEmpty ?? false)
          ? '${main.note}${main.note.isNotEmpty ? " " : ""}[Override: ${main.overrideReason}]'
          : main.note;
      rows.add(
        _ExportRowSpec(
          task: main,
          mainTaskTitle: main.title,
          subtaskTitle: '-',
          isMainRow: true,
          formattedNote: mainNote,
        ),
      );

      final subs = pool.values
          .where((s) => !s.isDeleted && s.parentTaskId == main.id)
          .toList()
        ..sort((a, b) => a.orderIndex.compareTo(b.orderIndex));

      for (final sub in subs) {
        if (!includedIds.add(sub.id)) continue;
        rows.add(
          _ExportRowSpec(
            task: sub,
            mainTaskTitle: '',
            subtaskTitle: sub.title,
            isMainRow: false,
            formattedNote: sub.note,
          ),
        );
      }
    }

    // Include any standalone subtasks passed in sourceTasks whose parent wasn't in mainTasks
    String? lastStandaloneParentId;
    for (final sub in sourceTasks.where((t) => t.isSubtask && !t.isDeleted && explicitSubIds.contains(t.id))) {
      if (!includedIds.add(sub.id)) continue;
      final parent = sub.parentTaskId != null ? pool[sub.parentTaskId!] : null;
      final showParent = sub.parentTaskId == null || sub.parentTaskId != lastStandaloneParentId;
      lastStandaloneParentId = sub.parentTaskId;
      rows.add(
        _ExportRowSpec(
          task: sub,
          mainTaskTitle: showParent ? (parent?.title ?? 'Parent Main Task') : '',
          subtaskTitle: sub.title,
          isMainRow: false,
          formattedNote: sub.note,
        ),
      );
    }

    return rows;
  }

  /// Builds Section A rows: New Main Tasks (+ their subtasks) PLUS highlighted Past-Task New Subtasks
  static List<_ExportRowSpec> _buildSectionANewRows({
    required Meeting meeting,
    required List<TaskItem> newTasks,
    required List<TaskItem> newSubtasksForPastTasks,
    required List<TaskItem> allTasksPool,
  }) {
    final pool = <String, TaskItem>{
      for (final t in allTasksPool) t.id: t,
      for (final t in newTasks) t.id: t,
      for (final t in newSubtasksForPastTasks) t.id: t,
    };

    final rows = <_ExportRowSpec>[];
    final seenIds = <String>{};

    final newMains = newTasks.where((t) => t.isMainTask && !t.isDeleted).toList();
    for (final main in newMains) {
      if (!seenIds.add(main.id)) continue;
      rows.add(
        _ExportRowSpec(
          task: main,
          mainTaskTitle: main.title,
          subtaskTitle: '-',
          isMainRow: true,
          formattedNote: main.note,
        ),
      );
      final subs = pool.values
          .where((s) => !s.isDeleted && s.parentTaskId == main.id)
          .toList()
        ..sort((a, b) => a.orderIndex.compareTo(b.orderIndex));
      for (final sub in subs) {
        if (!seenIds.add(sub.id)) continue;
        rows.add(
          _ExportRowSpec(
            task: sub,
            mainTaskTitle: '',
            subtaskTitle: sub.title,
            isMainRow: false,
            formattedNote: sub.note,
          ),
        );
      }
    }

    // Subtasks added during this meeting under a PAST meeting's Main Task (distinct color & note!)
    final orphanSubs = [
      ...newSubtasksForPastTasks,
      ...newTasks.where((t) => t.isSubtask && !t.isDeleted),
    ]..sort((a, b) {
        final cmp = (a.parentTaskId ?? '').compareTo(b.parentTaskId ?? '');
        return cmp != 0 ? cmp : a.orderIndex.compareTo(b.orderIndex);
      });
    String? lastOrphanParentId;
    for (final sub in orphanSubs) {
      if (!seenIds.add(sub.id)) continue;
      final parent = sub.parentTaskId != null ? pool[sub.parentTaskId!] : null;
      final isPastParent = parent == null || parent.meetingId != meeting.id;
      final parentTitle = parent?.title ?? 'Past Main Task';
      final originStr = _dateOnlyFormat.format(parent?.originMeetingDate ?? sub.originMeetingDate);
      final prefix = isPastParent
          ? '[New subtask added for past meeting task "$parentTitle" (Origin: $originStr)]'
          : '';
      final fullNote = prefix.isNotEmpty
          ? (sub.note.trim().isNotEmpty ? '$prefix - ${sub.note.trim()}' : prefix)
          : sub.note;
      final showParent = sub.parentTaskId == null || sub.parentTaskId != lastOrphanParentId;
      lastOrphanParentId = sub.parentTaskId;

      rows.add(
        _ExportRowSpec(
          task: sub,
          mainTaskTitle: showParent ? (isPastParent ? '$parentTitle (Past Session)' : parentTitle) : '',
          subtaskTitle: sub.title,
          isMainRow: false,
          isNewSubtaskForPastMainTask: isPastParent,
          formattedNote: fullNote,
        ),
      );
    }

    return rows;
  }

  /// Helper to build customizable organization letterhead banner for PDF reports
  static pw.Widget _buildHeaderBanner({
    required AppSettings? settings,
    required String defaultTitle,
    required String subtitle,
    required PdfColor primaryColor,
    required PdfColor accentColor,
    required PdfColor borderCol,
  }) {
    pw.Widget? letterheadWidget;
    if (settings != null &&
        settings.enableLetterhead &&
        settings.letterheadBase64 != null &&
        settings.letterheadBase64!.isNotEmpty) {
      try {
        final imageBytes = base64Decode(settings.letterheadBase64!);
        final img = pw.MemoryImage(imageBytes);

        pw.Alignment align = pw.Alignment.center;
        if (settings.letterheadAlignment == 'LEFT') align = pw.Alignment.centerLeft;
        if (settings.letterheadAlignment == 'RIGHT') align = pw.Alignment.centerRight;

        letterheadWidget = pw.Container(
          height: settings.letterheadHeight,
          width: double.infinity,
          alignment: align,
          padding: const pw.EdgeInsets.only(bottom: 8),
          child: pw.Image(
            img,
            fit: settings.letterheadAlignment == 'FULL_WIDTH' ? pw.BoxFit.fitWidth : pw.BoxFit.contain,
          ),
        );
      } catch (e) {
        debugPrint('[LETTERHEAD RENDER ERROR] $e');
      }
    }

    final orgName = (settings != null && settings.organizationName.isNotEmpty)
        ? settings.organizationName.toUpperCase()
        : defaultTitle;
    final rawSub = settings?.organizationSubtitle.trim() ?? '';
    final orgSubtitle = rawSub == 'Office of the Secretariat & Executive Council' ? '' : rawSub;
    final cleanOrgName = orgName == 'INSTITUTIONAL STEERING COMMITTEE' ? 'NOON INSTITUTE MANAGEMENT COMMITTEE' : orgName;

    return pw.Container(
      padding: const pw.EdgeInsets.only(bottom: 12),
      decoration: pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: borderCol, width: 1))),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          if (letterheadWidget != null) letterheadWidget,
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            crossAxisAlignment: pw.CrossAxisAlignment.end,
            children: [
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    cleanOrgName,
                    style: pw.TextStyle(color: primaryColor, fontSize: 10, fontWeight: pw.FontWeight.bold),
                  ),
                  if (orgSubtitle.isNotEmpty) ...[
                    pw.SizedBox(height: 2),
                    pw.Text(
                      orgSubtitle,
                      style: const pw.TextStyle(color: PdfColors.grey700, fontSize: 8),
                    ),
                  ],
                ],
              ),
              pw.Text(
                subtitle,
                style: pw.TextStyle(color: accentColor, fontSize: 9, fontWeight: pw.FontWeight.bold),
              ),
            ],
          ),
        ],
      ),
    );
  }

  static pw.Widget _buildStyledPdfTable({
    required List<String> headers,
    required List<(List<String> cells, bool isMain, bool isPastSubHighlight)> rows,
    required PdfColor navyColor,
    required PdfColor creamBg,
    required PdfColor borderCol,
    double headerFontSize = 8.0,
    double cellFontSize = 7.2,
  }) {
    final mainRowBg = PdfColor.fromHex('#EEF2F6');
    final pastSubBg = PdfColor.fromHex('#FEF3C7'); // Distinct amber highlight for new subtask on past task
    final pastSubText = PdfColor.fromHex('#92400E');

    return pw.Table(
      border: pw.TableBorder.all(color: borderCol, width: 0.5),
      children: [
        pw.TableRow(
          decoration: pw.BoxDecoration(color: creamBg),
          children: headers
              .map(
                (h) => pw.Padding(
                  padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 5),
                  child: pw.Text(
                    h,
                    style: pw.TextStyle(fontSize: headerFontSize, fontWeight: pw.FontWeight.bold, color: navyColor),
                  ),
                ),
              )
              .toList(),
        ),
        ...rows.map((row) {
          final cells = row.$1;
          final isMain = row.$2;
          final isPastSub = row.$3;
          final bg = isPastSub ? pastSubBg : (isMain ? mainRowBg : PdfColors.white);
          final txtColor = isPastSub ? pastSubText : (isMain ? navyColor : PdfColors.black);
          return pw.TableRow(
            decoration: pw.BoxDecoration(color: bg),
            children: cells
                .map(
                  (c) => pw.Padding(
                    padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 4),
                    child: pw.Text(
                      _pdfSafe(c),
                      style: pw.TextStyle(
                        fontSize: cellFontSize,
                        fontWeight: (isMain || isPastSub) ? pw.FontWeight.bold : pw.FontWeight.normal,
                        color: txtColor,
                      ),
                    ),
                  ),
                )
                .toList(),
          );
        }),
      ],
    );
  }

  // ============================================================================
  // 1. MEETING PROCEEDINGS EXPORT (EXCEL & PDF)
  // Sections:
  //   A: New Tasks & Subtasks (plus Past-Task New Subtasks highlighted & noted)
  //   B: Past Tasks Carried Forward (with all Subtasks & details)
  //   C: State Transfers ONLY
  //   D: Deadline Changes (Separate Section)
  // ============================================================================

  static Uint8List buildMeetingExcelBytes({
    required Meeting meeting,
    required List<TaskItem> newTasks,
    List<TaskItem> newSubtasksForPastTasks = const [],
    required List<TaskItem> carriedTasks,
    required List<ActivityLog> workDoneLogs,
    List<ActivityLog> deadlineChangeLogs = const [],
    List<TaskItem> allTasks = const [],
    required List<Member> members,
  }) {
    final excel = Excel.createExcel();
    final meetingDateStr = _dateOnlyFormat.format(meeting.meetingDate);
    final pool = [...allTasks, ...newTasks, ...newSubtasksForPastTasks, ...carriedTasks];

    final sectionARows = _buildSectionANewRows(
      meeting: meeting,
      newTasks: newTasks,
      newSubtasksForPastTasks: newSubtasksForPastTasks,
      allTasksPool: pool,
    );
    final sectionBRows = _buildOrderedHierarchyRows(carriedTasks, pool);
    final stateTransfers = workDoneLogs
        .where((l) => l.oldState != 'NEW' && !AppState.isDeadlineChangeLog(l) && l.oldState != l.newState)
        .toList();
    final deadlineChanges = [
      ...deadlineChangeLogs,
      ...workDoneLogs.where((l) => AppState.isDeadlineChangeLog(l) && !deadlineChangeLogs.any((d) => d.id == l.id)),
    ];

    // Sheet 1: Executive Session Summary
    final summarySheet = excel['Session Summary'];
    excel.setDefaultSheet('Session Summary');
    summarySheet.appendRow([TextCellValue('INSTITUTIONAL MEETING PROCEEDINGS - EXECUTIVE SUMMARY')]);
    summarySheet.appendRow([TextCellValue('Meeting Date:'), TextCellValue(meetingDateStr)]);
    summarySheet.appendRow([TextCellValue('Title:'), TextCellValue(meeting.title)]);
    summarySheet.appendRow([TextCellValue('Session Status:'), TextCellValue(meeting.status)]);
    summarySheet.appendRow([TextCellValue('Total Attendees:'), IntCellValue(meeting.attendeeMemberIds.length)]);
    summarySheet.appendRow([TextCellValue('Notes / Minutes:'), TextCellValue(meeting.notes)]);
    summarySheet.appendRow([TextCellValue('')]);
    summarySheet.appendRow([TextCellValue('Section A (New Tasks & Subtasks):'), IntCellValue(sectionARows.length)]);
    summarySheet.appendRow([TextCellValue('Section B (Carried Forward Tasks & Subtasks):'), IntCellValue(sectionBRows.length)]);
    summarySheet.appendRow([TextCellValue('Section C (State Transfers):'), IntCellValue(stateTransfers.length)]);
    summarySheet.appendRow([TextCellValue('Section D (Deadline Changes):'), IntCellValue(deadlineChanges.length)]);

    // Sheet 2: Section A - New Tasks & Subtasks
    final newTasksSheet = excel['Section A - New Tasks'];
    newTasksSheet.appendRow([
      TextCellValue('Main Task'),
      TextCellValue('Subtask'),
      TextCellValue('Description'),
      TextCellValue('Status'),
      TextCellValue('Assigned Persons'),
      TextCellValue('Initiate Date'),
      TextCellValue('Deadline'),
      TextCellValue('Deadline Status'),
      TextCellValue('Notes'),
    ]);

    final pastSubCellStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#FEF3C7'),
      fontColorHex: ExcelColor.fromHexString('#92400E'),
      bold: true,
    );
    final mainTaskCellStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#EEF2F6'),
      bold: true,
    );

    for (final spec in sectionARows) {
      final t = spec.task;
      final rowIdx = newTasksSheet.maxRows;
      newTasksSheet.appendRow([
        TextCellValue(spec.mainTaskTitle),
        TextCellValue(spec.subtaskTitle),
        TextCellValue(t.description),
        TextCellValue(t.status),
        TextCellValue(_formatAssignees(t.assignedMemberIds, members)),
        TextCellValue(_dateOnlyFormat.format(t.initiateDate)),
        TextCellValue(t.deadline != null ? _dateOnlyFormat.format(t.deadline!) : 'None'),
        TextCellValue(_formatDeadlineStatus(t)),
        TextCellValue(spec.formattedNote),
      ]);
      if (spec.isNewSubtaskForPastMainTask || spec.isMainRow) {
        final style = spec.isNewSubtaskForPastMainTask ? pastSubCellStyle : mainTaskCellStyle;
        for (int col = 0; col < 9; col++) {
          newTasksSheet
              .cell(CellIndex.indexByColumnRow(columnIndex: col, rowIndex: rowIdx))
              .cellStyle = style;
        }
      }
    }

    // Sheet 3: Section B - Carried Forward Tasks & Subtasks
    final carriedSheet = excel['Section B - Carried Forward'];
    carriedSheet.appendRow([
      TextCellValue('Main Task'),
      TextCellValue('Subtask'),
      TextCellValue('Description'),
      TextCellValue('Status'),
      TextCellValue('Assigned Persons'),
      TextCellValue('Origin Session Date'),
      TextCellValue('Initiate Date'),
      TextCellValue('Deadline'),
      TextCellValue('Deadline Status'),
      TextCellValue('Notes'),
    ]);
    for (final spec in sectionBRows) {
      final t = spec.task;
      final rowIdx = carriedSheet.maxRows;
      carriedSheet.appendRow([
        TextCellValue(spec.mainTaskTitle),
        TextCellValue(spec.subtaskTitle),
        TextCellValue(t.description),
        TextCellValue(t.status),
        TextCellValue(_formatAssignees(t.assignedMemberIds, members)),
        TextCellValue(_dateOnlyFormat.format(t.originMeetingDate)),
        TextCellValue(_dateOnlyFormat.format(t.initiateDate)),
        TextCellValue(t.deadline != null ? _dateOnlyFormat.format(t.deadline!) : 'None'),
        TextCellValue(_formatDeadlineStatus(t)),
        TextCellValue(spec.formattedNote),
      ]);
      if (spec.isMainRow) {
        for (int col = 0; col < 10; col++) {
          carriedSheet
              .cell(CellIndex.indexByColumnRow(columnIndex: col, rowIndex: rowIdx))
              .cellStyle = mainTaskCellStyle;
        }
      }
    }

    // Sheet 4: Section C - State Transfers ONLY
    final stateSheet = excel['Section C - State Transfers'];
    stateSheet.appendRow([
      TextCellValue('Timestamp'),
      TextCellValue('Main Task'),
      TextCellValue('Subtask'),
      TextCellValue('Previous State'),
      TextCellValue('New State'),
      TextCellValue('State Transfer'),
      TextCellValue('Authorized Officer'),
      TextCellValue('Executive Override?'),
      TextCellValue('Recorded Note'),
    ]);
    for (final log in stateTransfers) {
      final (mainTitle, subTitle) = _splitHierarchyTitle(log, pool);
      stateSheet.appendRow([
        TextCellValue(_dateFormat.format(log.timestamp)),
        TextCellValue(mainTitle),
        TextCellValue(subTitle),
        TextCellValue(log.oldState),
        TextCellValue(log.newState),
        TextCellValue('${log.oldState} -> ${log.newState}'),
        TextCellValue(log.userName),
        TextCellValue(log.isOverride ? 'YES (OVERRIDE)' : 'No'),
        TextCellValue(log.note.isNotEmpty ? log.note : (log.overrideReason ?? '')),
      ]);
    }

    // Sheet 5: Section D - Deadline Changes (Separate Section)
    final deadlineSheet = excel['Section D - Deadline Changes'];
    deadlineSheet.appendRow([
      TextCellValue('Timestamp'),
      TextCellValue('Main Task'),
      TextCellValue('Subtask'),
      TextCellValue('Updated Deadline'),
      TextCellValue('Authorized Officer'),
      TextCellValue('Deadline Change Details'),
    ]);
    for (final log in deadlineChanges) {
      final (mainTitle, subTitle) = _splitHierarchyTitle(log, pool);
      deadlineSheet.appendRow([
        TextCellValue(_dateFormat.format(log.timestamp)),
        TextCellValue(mainTitle),
        TextCellValue(subTitle),
        TextCellValue(log.oldState == 'DEADLINE' ? log.newState : log.note.replaceFirst('Deadline adjusted to:', '').trim()),
        TextCellValue(log.userName),
        TextCellValue(log.note),
      ]);
    }

    if (excel.tables.containsKey('Sheet1')) {
      excel.delete('Sheet1');
    }

    final fileBytes = excel.save()!;
    return Uint8List.fromList(fileBytes);
  }

  static Future<String> exportMeetingToExcel({
    required Meeting meeting,
    required List<TaskItem> newTasks,
    List<TaskItem> newSubtasksForPastTasks = const [],
    required List<TaskItem> carriedTasks,
    required List<ActivityLog> workDoneLogs,
    List<ActivityLog> deadlineChangeLogs = const [],
    List<TaskItem> allTasks = const [],
    required List<Member> members,
  }) async {
    final bytes = buildMeetingExcelBytes(
      meeting: meeting,
      newTasks: newTasks,
      newSubtasksForPastTasks: newSubtasksForPastTasks,
      carriedTasks: carriedTasks,
      workDoneLogs: workDoneLogs,
      deadlineChangeLogs: deadlineChangeLogs,
      allTasks: allTasks,
      members: members,
    );
    final filename = '${formatMeetingExportBaseName(meeting)}.xlsx';

    return await _saveFile(filename: filename, bytes: bytes, ext: 'xlsx', mimeType: MimeType.microsoftExcel);
  }

  /// Exports the meeting proceedings to formal Institutional PDF (with interactive Preview, Share & Download)
  static Future<void> exportMeetingToPdf({
    BuildContext? context,
    required Meeting meeting,
    required List<TaskItem> newTasks,
    List<TaskItem> newSubtasksForPastTasks = const [],
    required List<TaskItem> carriedTasks,
    required List<ActivityLog> workDoneLogs,
    List<ActivityLog> deadlineChangeLogs = const [],
    List<TaskItem> allTasks = const [],
    required List<Member> members,
    AppSettings? settings,
  }) async {
    final pdf = pw.Document();
    final meetingDateStr = _dateOnlyFormat.format(meeting.meetingDate);
    final pool = [...allTasks, ...newTasks, ...newSubtasksForPastTasks, ...carriedTasks];

    final sectionARows = _buildSectionANewRows(
      meeting: meeting,
      newTasks: newTasks,
      newSubtasksForPastTasks: newSubtasksForPastTasks,
      allTasksPool: pool,
    );
    final sectionBRows = _buildOrderedHierarchyRows(carriedTasks, pool);
    final stateTransfers = workDoneLogs
        .where((l) => l.oldState != 'NEW' && !AppState.isDeadlineChangeLog(l) && l.oldState != l.newState)
        .toList();
    final deadlineChanges = [
      ...deadlineChangeLogs,
      ...workDoneLogs.where((l) => AppState.isDeadlineChangeLog(l) && !deadlineChangeLogs.any((d) => d.id == l.id)),
    ];

    final navyColor = settings != null ? PdfColor.fromHex(settings.primaryColorHex) : PdfColor.fromHex('#1F3A5F');
    final goldColor = settings != null ? PdfColor.fromHex(settings.accentColorHex) : PdfColor.fromHex('#B8923A');
    final creamBg = PdfColor.fromHex('#FAF7F0');
    final borderCol = PdfColor.fromHex('#DDD5C7');

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4.landscape,
        margin: const pw.EdgeInsets.all(28),
        header: (pw.Context context) {
          return _buildHeaderBanner(
            settings: settings,
            defaultTitle: 'INSTITUTIONAL MEETING PROCEEDINGS & DOCKET RECORD',
            subtitle: 'SESSION DATE: $meetingDateStr',
            primaryColor: navyColor,
            accentColor: goldColor,
            borderCol: borderCol,
          );
        },
        footer: (pw.Context context) {
          return pw.Container(
            margin: const pw.EdgeInsets.only(top: 12),
            padding: const pw.EdgeInsets.only(top: 6),
            decoration: pw.BoxDecoration(border: pw.Border(top: pw.BorderSide(color: borderCol, width: 0.5))),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text('OFFICIAL INSTITUTIONAL RECORD - AUDIT COMPLIANT', style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey600)),
                pw.Text('Page ${context.pageNumber} of ${context.pagesCount}', style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey600)),
              ],
            ),
          );
        },
        build: (pw.Context context) => [
          // Session Summary Banner
          pw.Container(
            padding: const pw.EdgeInsets.all(14),
            decoration: pw.BoxDecoration(color: creamBg, border: pw.Border.all(color: borderCol)),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  meeting.title.isNotEmpty ? meeting.title.toUpperCase() : 'EXECUTIVE COUNCIL SESSION',
                  style: pw.TextStyle(fontSize: 15, fontWeight: pw.FontWeight.bold, color: navyColor),
                ),
                pw.SizedBox(height: 5),
                pw.Row(
                  children: [
                    pw.Text('Status: ${meeting.status.toUpperCase()}', style: pw.TextStyle(fontSize: 9.5, fontWeight: pw.FontWeight.bold, color: goldColor)),
                    pw.SizedBox(width: 20),
                    pw.Text('Attendees Recorded: ${meeting.attendeeMemberIds.length}', style: const pw.TextStyle(fontSize: 9.5, color: PdfColors.grey700)),
                  ],
                ),
                if (meeting.notes.isNotEmpty) ...[
                  pw.SizedBox(height: 5),
                  pw.Text('Minutes / Summary Notes: ${meeting.notes}', style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey800)),
                ],
              ],
            ),
          ),
          pw.SizedBox(height: 16),

          // SECTION A: NEW TASKS & SUBTASKS ADDED
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            color: navyColor,
            child: pw.Text(
              'SECTION A: NEW TASKS & SUBTASKS ADDED IN THIS SESSION (${sectionARows.length} ITEMS)',
              style: pw.TextStyle(color: PdfColors.white, fontSize: 9.5, fontWeight: pw.FontWeight.bold),
            ),
          ),
          pw.SizedBox(height: 5),
          if (sectionARows.any((r) => r.isNewSubtaskForPastMainTask))
            pw.Padding(
              padding: const pw.EdgeInsets.only(bottom: 5),
              child: pw.Text(
                '* Amber-highlighted rows indicate new subtasks added in this session under a past meeting main task.',
                style: pw.TextStyle(fontSize: 7.5, fontStyle: pw.FontStyle.italic, color: PdfColor.fromHex('#92400E')),
              ),
            ),
          if (sectionARows.isEmpty)
            pw.Text('No new tasks or subtasks initiated during this session.', style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey600))
          else
            _buildStyledPdfTable(
              headers: ['Main Task', 'Subtask', 'Description', 'Status', 'Assigned Persons', 'Initiated', 'Deadline', 'Notes'],
              rows: sectionARows.map((spec) {
                final t = spec.task;
                return (
                  [
                    spec.mainTaskTitle,
                    spec.subtaskTitle,
                    t.description,
                    t.status,
                    _formatAssignees(t.assignedMemberIds, members),
                    _dateOnlyFormat.format(t.initiateDate),
                    t.deadline != null ? _dateOnlyFormat.format(t.deadline!) : '-',
                    spec.formattedNote,
                  ],
                  spec.isMainRow,
                  spec.isNewSubtaskForPastMainTask,
                );
              }).toList(),
              navyColor: navyColor,
              creamBg: creamBg,
              borderCol: borderCol,
            ),
          pw.SizedBox(height: 16),

          // SECTION B: CARRIED FORWARD TASKS & SUBTASKS
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            color: navyColor,
            child: pw.Text(
              'SECTION B: PAST TASKS CARRIED FORWARD WITH SUBTASKS (${sectionBRows.length} ITEMS)',
              style: pw.TextStyle(color: PdfColors.white, fontSize: 9.5, fontWeight: pw.FontWeight.bold),
            ),
          ),
          pw.SizedBox(height: 5),
          if (sectionBRows.isEmpty)
            pw.Text('No pending or in-progress tasks carried from prior sessions.', style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey600))
          else
            _buildStyledPdfTable(
              headers: ['Main Task', 'Subtask', 'Description', 'Status', 'Assigned Persons', 'Origin Date', 'Initiated', 'Deadline', 'Notes'],
              rows: sectionBRows.map((spec) {
                final t = spec.task;
                return (
                  [
                    spec.mainTaskTitle,
                    spec.subtaskTitle,
                    t.description,
                    t.status,
                    _formatAssignees(t.assignedMemberIds, members),
                    _dateOnlyFormat.format(t.originMeetingDate),
                    _dateOnlyFormat.format(t.initiateDate),
                    t.deadline != null ? _dateOnlyFormat.format(t.deadline!) : '-',
                    spec.formattedNote,
                  ],
                  spec.isMainRow,
                  false,
                );
              }).toList(),
              navyColor: navyColor,
              creamBg: creamBg,
              borderCol: borderCol,
            ),
          pw.SizedBox(height: 16),

          // SECTION C: STATE TRANSFERS ONLY
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            color: navyColor,
            child: pw.Text(
              'SECTION C: STATE TRANSFERS (${stateTransfers.length})',
              style: pw.TextStyle(color: PdfColors.white, fontSize: 9.5, fontWeight: pw.FontWeight.bold),
            ),
          ),
          pw.SizedBox(height: 5),
          if (stateTransfers.isEmpty)
            pw.Text('No task state transfers occurred during this session.', style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey600))
          else
            pw.TableHelper.fromTextArray(
              headers: ['Timestamp', 'Main Task', 'Subtask', 'State Transfer', 'Officer', 'Override?', 'Note'],
              data: stateTransfers.map((log) {
                final (mainTitle, subTitle) = _splitHierarchyTitle(log, pool);
                return [
                  _dateFormat.format(log.timestamp),
                  _pdfSafe(mainTitle),
                  _pdfSafe(subTitle),
                  _pdfSafe('${log.oldState} -> ${log.newState}'),
                  _pdfSafe(log.userName),
                  log.isOverride ? 'OVERRIDE' : '-',
                  _pdfSafe(log.note.isNotEmpty ? log.note : (log.overrideReason ?? '')),
                ];
              }).toList(),
              headerStyle: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold, color: navyColor),
              cellStyle: const pw.TextStyle(fontSize: 7.5),
              headerDecoration: pw.BoxDecoration(color: creamBg),
              border: pw.TableBorder.all(color: borderCol, width: 0.5),
            ),
          pw.SizedBox(height: 16),

          // SECTION D: DEADLINE CHANGES (SEPARATE SECTION)
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            color: goldColor,
            child: pw.Text(
              'SECTION D: DEADLINE CHANGES (${deadlineChanges.length})',
              style: pw.TextStyle(color: PdfColors.white, fontSize: 9.5, fontWeight: pw.FontWeight.bold),
            ),
          ),
          pw.SizedBox(height: 5),
          if (deadlineChanges.isEmpty)
            pw.Text('No deadline changes recorded during this session.', style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey600))
          else
            pw.TableHelper.fromTextArray(
              headers: ['Timestamp', 'Main Task', 'Subtask', 'Updated Deadline', 'Officer', 'Change Details'],
              data: deadlineChanges.map((log) {
                final (mainTitle, subTitle) = _splitHierarchyTitle(log, pool);
                final updatedTarget = log.oldState == 'DEADLINE'
                    ? log.newState
                    : log.note.replaceFirst('Deadline adjusted to:', '').trim();
                return [
                  _dateFormat.format(log.timestamp),
                  _pdfSafe(mainTitle),
                  _pdfSafe(subTitle),
                  _pdfSafe(updatedTarget),
                  _pdfSafe(log.userName),
                  _pdfSafe(log.note),
                ];
              }).toList(),
              headerStyle: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold, color: navyColor),
              cellStyle: const pw.TextStyle(fontSize: 7.5),
              headerDecoration: pw.BoxDecoration(color: creamBg),
              border: pw.TableBorder.all(color: borderCol, width: 0.5),
            ),
        ],
      ),
    );

    final navigator = context != null ? Navigator.of(context) : null;
    final pdfBytes = await pdf.save();
    final meetingPdfName = '${formatMeetingExportBaseName(meeting)}.pdf';
    await _presentPdfPreviewOrPrint(
      navigator: navigator,
      title: formatMeetingExportBaseName(meeting),
      filename: meetingPdfName,
      bytes: pdfBytes,
    );
  }

  // ============================================================================
  // 2. MASTER TASK LEDGER EXPORT (EXCEL & PDF)
  // Includes Main Task column + Subtask column right after Main Task + all details
  // ============================================================================

  static Future<String> exportTaskLedgerToExcel({
    required List<TaskItem> tasks,
    List<TaskItem> allTasks = const [],
    required List<Member> members,
    Map<String, String> trackByTaskId = const {},
    String filterName = 'ALL',
  }) async {
    final excel = Excel.createExcel();
    final sheet = excel['Master Task Ledger'];
    excel.setDefaultSheet('Master Task Ledger');

    final orderedRows = _buildOrderedHierarchyRows(tasks, [...allTasks, ...tasks]);

    sheet.appendRow([TextCellValue('OFFICIAL INSTITUTIONAL MASTER TASK LEDGER')]);
    sheet.appendRow([
      TextCellValue('Export Timestamp:'),
      TextCellValue(_dateFormat.format(DateTime.now())),
      TextCellValue('Filter:'),
      TextCellValue(filterName),
      TextCellValue('Total Records (Main + Subtasks):'),
      IntCellValue(orderedRows.length),
    ]);
    sheet.appendRow([TextCellValue('')]);

    sheet.appendRow([
      TextCellValue('Record ID'),
      TextCellValue('Track (M/P)'),
      TextCellValue('Main Task'),
      TextCellValue('Subtask'),
      TextCellValue('Description'),
      TextCellValue('Status'),
      TextCellValue('Assigned Persons'),
      TextCellValue('Initiate Date'),
      TextCellValue('Deadline'),
      TextCellValue('Deadline Status'),
      TextCellValue('Origin Session Date'),
      TextCellValue('Last Updated'),
      TextCellValue('Is Overridden?'),
      TextCellValue('Override Reason'),
      TextCellValue('Docket Note'),
    ]);

    final mainStyle = CellStyle(backgroundColorHex: ExcelColor.fromHexString('#EEF2F6'), bold: true);

    for (final spec in orderedRows) {
      final task = spec.task;
      final rowIdx = sheet.maxRows;
      final trackCode = trackByTaskId[task.id] ?? 'M';
      sheet.appendRow([
        TextCellValue(task.id),
        TextCellValue(trackCode),
        TextCellValue(spec.mainTaskTitle),
        TextCellValue(spec.subtaskTitle),
        TextCellValue(task.description),
        TextCellValue(task.status),
        TextCellValue(_formatAssignees(task.assignedMemberIds, members)),
        TextCellValue(_dateOnlyFormat.format(task.initiateDate)),
        TextCellValue(task.deadline != null ? _dateOnlyFormat.format(task.deadline!) : 'None'),
        TextCellValue(_formatDeadlineStatus(task)),
        TextCellValue(_dateOnlyFormat.format(task.originMeetingDate)),
        TextCellValue(_dateFormat.format(task.updatedAt)),
        TextCellValue(task.isOverridden ? 'YES' : 'NO'),
        TextCellValue(task.overrideReason ?? ''),
        TextCellValue(spec.formattedNote),
      ]);
      if (spec.isMainRow) {
        for (int col = 0; col < 15; col++) {
          sheet.cell(CellIndex.indexByColumnRow(columnIndex: col, rowIndex: rowIdx)).cellStyle = mainStyle;
        }
      }
    }

    if (excel.tables.containsKey('Sheet1')) {
      excel.delete('Sheet1');
    }

    final fileBytes = excel.save()!;
    final filename = 'Task_Ledger_Export_${_dateOnlyFormat.format(DateTime.now())}.xlsx';
    return await _saveFile(filename: filename, bytes: Uint8List.fromList(fileBytes), ext: 'xlsx', mimeType: MimeType.microsoftExcel);
  }

  static Future<void> exportTaskLedgerToPdf({
    BuildContext? context,
    required List<TaskItem> tasks,
    List<TaskItem> allTasks = const [],
    required List<Member> members,
    Map<String, String> trackByTaskId = const {},
    String filterName = 'ALL',
    AppSettings? settings,
  }) async {
    final pdf = pw.Document();
    final navyColor = settings != null ? PdfColor.fromHex(settings.primaryColorHex) : PdfColor.fromHex('#1F3A5F');
    final goldColor = settings != null ? PdfColor.fromHex(settings.accentColorHex) : PdfColor.fromHex('#B8923A');
    final creamBg = PdfColor.fromHex('#FAF7F0');
    final borderCol = PdfColor.fromHex('#DDD5C7');

    final orderedRows = _buildOrderedHierarchyRows(tasks, [...allTasks, ...tasks]);

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4.landscape,
        margin: const pw.EdgeInsets.all(28),
        header: (pw.Context context) {
          return _buildHeaderBanner(
            settings: settings,
            defaultTitle: 'INSTITUTIONAL MASTER DOCKET LEDGER REGISTER',
            subtitle: 'SCOPE: $filterName | TOTAL ITEMS: ${orderedRows.length}',
            primaryColor: navyColor,
            accentColor: goldColor,
            borderCol: borderCol,
          );
        },
        footer: (pw.Context context) {
          return pw.Container(
            margin: const pw.EdgeInsets.only(top: 12),
            padding: const pw.EdgeInsets.only(top: 6),
            decoration: pw.BoxDecoration(border: pw.Border(top: pw.BorderSide(color: borderCol, width: 0.5))),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text('CONFIDENTIAL INSTITUTIONAL RECORD', style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey600)),
                pw.Text('Page ${context.pageNumber} of ${context.pagesCount}', style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey600)),
              ],
            ),
          );
        },
        build: (pw.Context context) => [
          _buildStyledPdfTable(
            headers: ['Track', 'Main Task', 'Subtask', 'Description', 'Status', 'Assigned Persons', 'Origin Date', 'Initiated', 'Deadline', 'Override?', 'Note'],
            rows: orderedRows.map((spec) {
              final t = spec.task;
              final trackCode = trackByTaskId[t.id] ?? 'M';
              return (
                [
                  trackCode,
                  spec.mainTaskTitle,
                  spec.subtaskTitle,
                  t.description,
                  t.status,
                  _formatAssignees(t.assignedMemberIds, members),
                  _dateOnlyFormat.format(t.originMeetingDate),
                  _dateOnlyFormat.format(t.initiateDate),
                  t.deadline != null ? _dateOnlyFormat.format(t.deadline!) : '-',
                  t.isOverridden ? 'OVERRIDE' : '-',
                  spec.formattedNote,
                ],
                spec.isMainRow,
                false,
              );
            }).toList(),
            navyColor: navyColor,
            creamBg: creamBg,
            borderCol: borderCol,
          ),
        ],
      ),
    );

    final navigator = context != null ? Navigator.of(context) : null;
    final pdfBytes = await pdf.save();
    await _presentPdfPreviewOrPrint(
      navigator: navigator,
      title: 'Task Ledger PDF Preview',
      filename: 'Task_Ledger_${_dateOnlyFormat.format(DateTime.now())}.pdf',
      bytes: pdfBytes,
    );
  }

  // ============================================================================
  // 3. STATISTICAL & EXECUTIVE REPORTS EXPORT (EXCEL & PDF)
  // Includes Main Task column + Subtask column right after Main Task + all details
  // ============================================================================

  static Future<String> exportReportToExcel({
    required int months,
    required List<TaskItem> periodTasks,
    List<TaskItem> allTasks = const [],
    required List<TaskItem> longPendingTasks,
    required List<Member> members,
    Map<String, String> trackByTaskId = const {},
    String reportScope = 'ALL MEETINGS (M + P)',
    required String completionRate,
  }) async {
    final excel = Excel.createExcel();
    final sheet = excel['Executive Audit Metrics'];
    excel.setDefaultSheet('Executive Audit Metrics');

    final mainTasksOnly = periodTasks.where((t) => t.isMainTask).toList();
    final kpiSource = mainTasksOnly.isNotEmpty ? mainTasksOnly : periodTasks;
    final orderedRows = _buildOrderedHierarchyRows(periodTasks, [...allTasks, ...periodTasks]);

    final pendingCount = kpiSource.where((t) => t.status == 'Pending').length;
    final inProgressCount = kpiSource.where((t) => t.status == 'In Progress').length;
    final completedCount = kpiSource.where((t) => t.status == 'Completed').length;
    final eliminatedCount = kpiSource.where((t) => t.status == 'Eliminated').length;

    sheet.appendRow([TextCellValue('EXECUTIVE STATISTICAL & DOCKET VELOCITY REPORT')]);
    sheet.appendRow([TextCellValue('Report Scope:'), TextCellValue(reportScope)]);
    sheet.appendRow([TextCellValue('Audit Horizon:'), TextCellValue('$months Months Window')]);
    sheet.appendRow([TextCellValue('Report Date:'), TextCellValue(_dateFormat.format(DateTime.now()))]);
    sheet.appendRow([TextCellValue('Total Main Tasks:'), IntCellValue(kpiSource.length)]);
    sheet.appendRow([TextCellValue('Total Docket Items (incl. Subtasks):'), IntCellValue(orderedRows.length)]);
    sheet.appendRow([TextCellValue('Completion Velocity:'), TextCellValue('$completionRate %')]);
    sheet.appendRow([TextCellValue('')]);

    sheet.appendRow([TextCellValue('STATUS BREAKDOWN')]);
    sheet.appendRow([TextCellValue('Completed:'), IntCellValue(completedCount)]);
    sheet.appendRow([TextCellValue('Pending:'), IntCellValue(pendingCount)]);
    sheet.appendRow([TextCellValue('In Progress:'), IntCellValue(inProgressCount)]);
    sheet.appendRow([TextCellValue('Eliminated:'), IntCellValue(eliminatedCount)]);
    sheet.appendRow([TextCellValue('')]);

    // Member Workload Sheet
    final workloadSheet = excel['Member Workload'];
    workloadSheet.appendRow([
      TextCellValue('Member Name'),
      TextCellValue('Designation'),
      TextCellValue('Total Assigned Items'),
      TextCellValue('Completed'),
      TextCellValue('In Progress'),
      TextCellValue('Pending'),
    ]);

    for (final member in members) {
      final assigned = orderedRows.map((r) => r.task).where((t) => t.assignedMemberIds.contains(member.id)).toList();
      workloadSheet.appendRow([
        TextCellValue(member.isActive ? member.name : '${member.name} [Past Member]'),
        TextCellValue(member.designation),
        IntCellValue(assigned.length),
        IntCellValue(assigned.where((t) => t.status == 'Completed').length),
        IntCellValue(assigned.where((t) => t.status == 'In Progress').length),
        IntCellValue(assigned.where((t) => t.status == 'Pending').length),
      ]);
    }

    // Long Pending Sheet
    final longPendingSheet = excel['Long Pending Tasks (>14 Days)'];
    longPendingSheet.appendRow([
      TextCellValue('Main Task'),
      TextCellValue('Description'),
      TextCellValue('Status'),
      TextCellValue('Assigned Persons'),
      TextCellValue('Initiated Date'),
      TextCellValue('Deadline'),
      TextCellValue('Days Dormant'),
      TextCellValue('Docket Note'),
    ]);
    for (final t in longPendingTasks) {
      final days = DateTime.now().difference(t.createdAt).inDays;
      longPendingSheet.appendRow([
        TextCellValue(t.title),
        TextCellValue(t.description),
        TextCellValue(t.status),
        TextCellValue(_formatAssignees(t.assignedMemberIds, members)),
        TextCellValue(_dateOnlyFormat.format(t.initiateDate)),
        TextCellValue(t.deadline != null ? _dateOnlyFormat.format(t.deadline!) : 'None'),
        IntCellValue(days),
        TextCellValue(t.note),
      ]);
    }

    // Complete Tasks & Subtasks Docket Sheet
    final docketSheet = excel['Complete Docket & Subtasks'];
    docketSheet.appendRow([
      TextCellValue('Record ID'),
      TextCellValue('Track (M/P)'),
      TextCellValue('Main Task'),
      TextCellValue('Subtask'),
      TextCellValue('Description'),
      TextCellValue('Status'),
      TextCellValue('Assigned Persons'),
      TextCellValue('Initiated Date'),
      TextCellValue('Target Deadline'),
      TextCellValue('Finished Date'),
      TextCellValue('Duration / Days Active'),
      TextCellValue('Executive Override?'),
      TextCellValue('Override Reason'),
      TextCellValue('Docket Notes / Remarks'),
    ]);

    final mainStyle = CellStyle(backgroundColorHex: ExcelColor.fromHexString('#EEF2F6'), bold: true);

    for (final spec in orderedRows) {
      final t = spec.task;
      final trackCode = trackByTaskId[t.id] ?? 'M';
      final deadlineStr = t.deadline != null ? _dateOnlyFormat.format(t.deadline!) : 'None';
      final isDone = t.status == 'Completed';
      final finishedStr = isDone ? _dateOnlyFormat.format(t.updatedAt) : (t.status == 'Eliminated' ? 'Eliminated' : 'Open');
      final durationStr = isDone
          ? '${t.updatedAt.difference(t.initiateDate).inDays} days to finish'
          : '${DateTime.now().difference(t.initiateDate).inDays} days active';

      final rowIdx = docketSheet.maxRows;
      docketSheet.appendRow([
        TextCellValue(t.id),
        TextCellValue(trackCode),
        TextCellValue(spec.mainTaskTitle),
        TextCellValue(spec.subtaskTitle),
        TextCellValue(t.description),
        TextCellValue(t.status),
        TextCellValue(_formatAssignees(t.assignedMemberIds, members)),
        TextCellValue(_dateOnlyFormat.format(t.initiateDate)),
        TextCellValue(deadlineStr),
        TextCellValue(finishedStr),
        TextCellValue(durationStr),
        TextCellValue(t.isOverridden ? 'YES (OVERRIDE)' : 'No'),
        TextCellValue(t.overrideReason ?? ''),
        TextCellValue(spec.formattedNote),
      ]);
      if (spec.isMainRow) {
        for (int col = 0; col < 14; col++) {
          docketSheet.cell(CellIndex.indexByColumnRow(columnIndex: col, rowIndex: rowIdx)).cellStyle = mainStyle;
        }
      }
    }

    if (excel.tables.containsKey('Sheet1')) {
      excel.delete('Sheet1');
    }

    final fileBytes = excel.save()!;
    final filename = 'Executive_Audit_Report_${months}M_${_dateOnlyFormat.format(DateTime.now())}.xlsx';
    return await _saveFile(filename: filename, bytes: Uint8List.fromList(fileBytes), ext: 'xlsx', mimeType: MimeType.microsoftExcel);
  }

  static Future<void> exportReportToPdf({
    BuildContext? context,
    required int months,
    required List<TaskItem> periodTasks,
    List<TaskItem> allTasks = const [],
    required List<TaskItem> longPendingTasks,
    required List<Member> members,
    Map<String, String> trackByTaskId = const {},
    String reportScope = 'ALL MEETINGS (M + P)',
    required String completionRate,
    AppSettings? settings,
  }) async {
    final pdf = pw.Document();
    final navyColor = settings != null ? PdfColor.fromHex(settings.primaryColorHex) : PdfColor.fromHex('#1F3A5F');
    final goldColor = settings != null ? PdfColor.fromHex(settings.accentColorHex) : PdfColor.fromHex('#B8923A');
    final creamBg = PdfColor.fromHex('#FAF7F0');
    final borderCol = PdfColor.fromHex('#DDD5C7');

    final mainTasksOnly = periodTasks.where((t) => t.isMainTask).toList();
    final kpiSource = mainTasksOnly.isNotEmpty ? mainTasksOnly : periodTasks;
    final orderedRows = _buildOrderedHierarchyRows(periodTasks, [...allTasks, ...periodTasks]);

    final pendingCount = kpiSource.where((t) => t.status == 'Pending').length;
    final inProgressCount = kpiSource.where((t) => t.status == 'In Progress').length;
    final completedCount = kpiSource.where((t) => t.status == 'Completed').length;
    final eliminatedCount = kpiSource.where((t) => t.status == 'Eliminated').length;

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4.landscape,
        margin: const pw.EdgeInsets.all(28),
        header: (pw.Context context) {
          return _buildHeaderBanner(
            settings: settings,
            defaultTitle: 'EXECUTIVE STATISTICAL & PROGRESS AUDIT REPORT',
            subtitle: '$reportScope | $months-MONTH HORIZON',
            primaryColor: navyColor,
            accentColor: goldColor,
            borderCol: borderCol,
          );
        },
        build: (pw.Context context) => [
          pw.Container(
            padding: const pw.EdgeInsets.all(14),
            decoration: pw.BoxDecoration(color: creamBg, border: pw.Border.all(color: borderCol)),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceAround,
              children: [
                _buildPdfMetric('MAIN TASKS', '${kpiSource.length}', navyColor),
                _buildPdfMetric('COMPLETED', '$completedCount', PdfColor.fromHex('#16A34A')),
                _buildPdfMetric('IN PROGRESS', '$inProgressCount', PdfColor.fromHex('#CA8A04')),
                _buildPdfMetric('PENDING', '$pendingCount', PdfColor.fromHex('#7C3AED')),
                _buildPdfMetric('ELIMINATED', '$eliminatedCount', PdfColor.fromHex('#DC2626')),
                _buildPdfMetric('COMPLETION RATE', '$completionRate%', goldColor),
              ],
            ),
          ),
          pw.SizedBox(height: 16),

          // Member Workload Table
          pw.Text('MEMBER WORKLOAD ALLOCATION (MAIN TASKS & SUBTASKS)', style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: navyColor)),
          pw.SizedBox(height: 6),
          pw.TableHelper.fromTextArray(
            headers: ['Member Name', 'Designation', 'Assigned Items', 'Completed', 'In Progress', 'Pending'],
            data: members
                .where((m) => m.isActive || orderedRows.any((r) => r.task.assignedMemberIds.contains(m.id)))
                .map((m) {
              final assigned = orderedRows.map((r) => r.task).where((t) => t.assignedMemberIds.contains(m.id)).toList();
              return [
                m.isActive ? m.name : '${m.name} [Past Member]',
                m.designation,
                '${assigned.length}',
                '${assigned.where((t) => t.status == 'Completed').length}',
                '${assigned.where((t) => t.status == 'In Progress').length}',
                '${assigned.where((t) => t.status == 'Pending').length}',
              ];
            }).toList(),
            headerStyle: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold, color: navyColor),
            cellStyle: const pw.TextStyle(fontSize: 7.5),
            headerDecoration: pw.BoxDecoration(color: creamBg),
            border: pw.TableBorder.all(color: borderCol, width: 0.5),
          ),
          pw.SizedBox(height: 16),

          // Long Pending Items
          pw.Text('CRITICAL LONG-PENDING ITEMS (> 14 DAYS DORMANT)', style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: PdfColor.fromHex('#DC2626'))),
          pw.SizedBox(height: 6),
          if (longPendingTasks.isEmpty)
            pw.Text('No dormant tasks exceeding 14 days.', style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey600))
          else
            pw.TableHelper.fromTextArray(
              headers: ['Main Task', 'Description', 'Status', 'Assigned Persons', 'Deadline', 'Days Dormant', 'Docket Note'],
              data: longPendingTasks.map((t) {
                final days = DateTime.now().difference(t.createdAt).inDays;
                return [
                  _pdfSafe(t.title),
                  _pdfSafe(t.description),
                  _pdfSafe(t.status),
                  _pdfSafe(_formatAssignees(t.assignedMemberIds, members)),
                  t.deadline != null ? _dateOnlyFormat.format(t.deadline!) : '-',
                  '$days days',
                  _pdfSafe(t.note),
                ];
              }).toList(),
              headerStyle: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold, color: navyColor),
              cellStyle: const pw.TextStyle(fontSize: 7.5),
              headerDecoration: pw.BoxDecoration(color: creamBg),
              border: pw.TableBorder.all(color: borderCol, width: 0.5),
            ),

          pw.SizedBox(height: 18),

          // Comprehensive Detailed Docket Table (Main Task + Subtask right after Main Task + All Details)
          pw.Text(
            'COMPREHENSIVE AUDIT TRAIL: ALL MAIN TASKS & SUBTASKS (${orderedRows.length} ITEMS)',
            style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: navyColor),
          ),
          pw.SizedBox(height: 6),
          _buildStyledPdfTable(
            headers: ['Track', 'Main Task', 'Subtask', 'Description', 'Status', 'Assigned Persons', 'Initiated', 'Deadline', 'Finished', 'Duration', 'Notes'],
            rows: orderedRows.map((spec) {
              final t = spec.task;
              final trackCode = trackByTaskId[t.id] ?? 'M';
              final deadlineStr = t.deadline != null ? _dateOnlyFormat.format(t.deadline!) : '-';
              final isDone = t.status == 'Completed';
              final finishedStr = isDone ? _dateOnlyFormat.format(t.updatedAt) : (t.status == 'Eliminated' ? 'Eliminated' : 'Open');
              final durationStr = isDone
                  ? '${t.updatedAt.difference(t.initiateDate).inDays}d done'
                  : '${DateTime.now().difference(t.initiateDate).inDays}d open';
              final statusDisplay = t.isOverridden ? '${t.status} (Override)' : t.status;

              return (
                [
                  trackCode,
                  spec.mainTaskTitle,
                  spec.subtaskTitle,
                  t.description,
                  statusDisplay,
                  _formatAssignees(t.assignedMemberIds, members),
                  _dateOnlyFormat.format(t.initiateDate),
                  deadlineStr,
                  finishedStr,
                  durationStr,
                  spec.formattedNote,
                ],
                spec.isMainRow,
                false,
              );
            }).toList(),
            navyColor: navyColor,
            creamBg: creamBg,
            borderCol: borderCol,
            headerFontSize: 7.5,
            cellFontSize: 6.8,
          ),
        ],
      ),
    );

    final navigator = context != null ? Navigator.of(context) : null;
    final pdfBytes = await pdf.save();
    await _presentPdfPreviewOrPrint(
      navigator: navigator,
      title: 'Executive Audit Report Preview',
      filename: 'Audit_Report_${months}M_${_dateOnlyFormat.format(DateTime.now())}.pdf',
      bytes: pdfBytes,
    );
  }

  static Future<void> _presentPdfPreviewOrPrint({
    required NavigatorState? navigator,
    required String title,
    required String filename,
    required Uint8List bytes,
  }) async {
    if (navigator != null && navigator.mounted) {
      await navigator.push(
        MaterialPageRoute(
          builder: (_) => PdfPreviewScreen(
            title: title,
            filename: filename,
            pdfBytes: bytes,
          ),
        ),
      );
      return;
    }
    await Printing.layoutPdf(
      onLayout: (PdfPageFormat format) async => bytes,
      name: filename,
    );
  }

  static Future<String> downloadPdfBytes({
    required String filename,
    required Uint8List bytes,
  }) async {
    return await _saveFile(
      filename: filename,
      bytes: bytes,
      ext: 'pdf',
      mimeType: MimeType.pdf,
    );
  }

  static pw.Widget _buildPdfMetric(String label, String value, PdfColor color) {
    return pw.Column(
      children: [
        pw.Text(value, style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold, color: color)),
        pw.SizedBox(height: 2),
        pw.Text(label, style: const pw.TextStyle(fontSize: 7, color: PdfColors.grey700)),
      ],
    );
  }

  static Future<String> _saveFile({
    required String filename,
    required Uint8List bytes,
    required String ext,
    required MimeType mimeType,
  }) async {
    try {
      return await saveExportedFile(
        filename: filename,
        bytes: bytes,
        ext: ext,
        mimeType: mimeType,
      );
    } catch (e) {
      debugPrint('[FILE SAVER FALLBACK] $e');
      return filename;
    }
  }
}

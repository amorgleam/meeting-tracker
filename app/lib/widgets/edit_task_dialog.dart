import 'package:flutter/material.dart';
import '../models/task_model.dart';
import '../state/app_state.dart';
import '../theme/institutional_theme.dart';
import 'deadline_picker_field.dart';

void showEditTaskDialog(BuildContext context, AppState appState, TaskItem task) {
  final parentTask = task.isSubtask ? appState.getParentMainTask(task) : null;
  final titleController = TextEditingController(text: task.title);
  final descController = TextEditingController(text: task.description);
  final noteController = TextEditingController(text: task.note);
  final Set<String> assignedIds = {...task.assignedMemberIds};
  DateTime? selectedDeadline = task.deadline;

  // Show active members plus any past member already assigned to this task
  final selectableMembers = appState.members
      .where((m) => m.isActive || task.assignedMemberIds.contains(m.id))
      .toList();

  showDialog(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (context, setDialogState) => Dialog(
        backgroundColor: InstitutionalTheme.creamCard,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(3),
          side: const BorderSide(color: InstitutionalTheme.borderLedger),
        ),
        child: Container(
          padding: const EdgeInsets.all(24),
          constraints: const BoxConstraints(maxWidth: 600),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.edit_note, color: InstitutionalTheme.primaryNavy, size: 22),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        task.isMainTask ? 'EDIT MAIN TASK DETAILS' : 'EDIT SUBTASK DETAILS',
                        style: const TextStyle(
                          fontFamily: 'serif',
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: InstitutionalTheme.primaryNavy,
                        ),
                      ),
                    ),
                  ],
                ),
                if (parentTask != null) ...[
                  const SizedBox(height: 8),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: InstitutionalTheme.creamSurface,
                      border: Border.all(color: InstitutionalTheme.borderLedger),
                      borderRadius: BorderRadius.circular(2),
                    ),
                    child: Text(
                      'MAIN TASK: ${parentTask.title}',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: InstitutionalTheme.primaryNavy,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                const Divider(),
                const SizedBox(height: 12),
                TextField(
                  controller: titleController,
                  decoration: InputDecoration(
                    labelText: task.isMainTask ? 'Main Task Title *' : 'Subtask Title *',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: descController,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Description / Scope',
                    hintText: 'Formal scope or action details',
                  ),
                ),
                const SizedBox(height: 14),
                DeadlinePickerField(
                  initiateDate: task.initiateDate,
                  initialDeadline: selectedDeadline,
                  onDeadlineChanged: (d) => setDialogState(() => selectedDeadline = d),
                ),
                const SizedBox(height: 14),
                const Text(
                  'ASSIGNED PERSONS:',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: InstitutionalTheme.primaryNavy,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: selectableMembers.map((m) {
                    final isAssigned = assignedIds.contains(m.id);
                    final label = m.isActive ? m.name : '${m.name} (Past)';
                    return FilterChip(
                      label: Text(label),
                      selected: isAssigned,
                      selectedColor: const Color(0x33B8923A),
                      checkmarkColor: InstitutionalTheme.primaryNavy,
                      labelStyle: TextStyle(
                        fontSize: 12,
                        fontWeight: isAssigned ? FontWeight.w700 : FontWeight.w500,
                        color: InstitutionalTheme.primaryNavy,
                      ),
                      onSelected: (val) {
                        setDialogState(() {
                          if (val) {
                            assignedIds.add(m.id);
                          } else {
                            assignedIds.remove(m.id);
                          }
                        });
                      },
                    );
                  }).toList(),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: noteController,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Docket Notes / Remarks',
                    hintText: 'Record observations, progress remarks, or directives',
                  ),
                ),
                const SizedBox(height: 20),
                Wrap(
                  alignment: WrapAlignment.end,
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    OutlinedButton(
                      onPressed: () => Navigator.of(ctx).pop(),
                      child: const Text('CANCEL'),
                    ),
                    ElevatedButton.icon(
                      onPressed: () {
                        if (titleController.text.trim().isEmpty) return;
                        appState.editTask(
                          taskId: task.id,
                          title: titleController.text.trim(),
                          description: descController.text.trim(),
                          assignedMemberIds: assignedIds.toList(),
                          deadline: selectedDeadline,
                          note: noteController.text.trim(),
                        );
                        Navigator.of(ctx).pop();
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              task.isMainTask
                                  ? 'Main task details updated.'
                                  : 'Subtask details updated.',
                            ),
                            backgroundColor: InstitutionalTheme.statusCompleted,
                          ),
                        );
                      },
                      icon: const Icon(Icons.save_outlined, size: 16),
                      label: const Text('SAVE CHANGES'),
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

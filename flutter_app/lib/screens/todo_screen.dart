import 'package:material_ui/material_ui.dart';

import '../models/study_models.dart';
import '../state/study_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';
import '../widgets/motion.dart';

class TodoScreen extends StatefulWidget {
  const TodoScreen({
    required this.controller,
    this.onStartFocus,
    super.key,
  });

  final StudyController controller;
  final VoidCallback? onStartFocus;

  @override
  State<TodoScreen> createState() => _TodoScreenState();
}

class _TodoScreenState extends State<TodoScreen> {
  final _scrollController = ScrollController();
  int _filter = 0; // 0=Semua, 1=Aktif, 2=Selesai, 3=Berulang
  String _search = '';

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _showAiBreakdownDialog() async {
    final ctrl = TextEditingController();
    final goal = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Pecah Target dengan AI'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: 'Mis. Siap UTS Algoritma minggu depan',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(ctrl.text.trim()),
            child: const Text('Pecah'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (goal == null || goal.isEmpty || !mounted) return;
    try {
      final task = await widget.controller.aiBreakdownGoal(goal);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
              'Berhasil dibuat: "${task.title}" (${task.subtasks.length} sub-tugas)!'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Future<void> _showAiPlanSheet() async {
    try {
      final plan = await widget.controller.aiPlanTasks();
      if (!mounted) return;
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (context) {
          final dark = Theme.of(context).brightness == Brightness.dark;
          return Container(
            constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(context).height * 0.8),
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            decoration: BoxDecoration(
              color: dark ? AppColors.surface : Colors.white,
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(24)),
            ),
            child: SafeArea(
              top: false,
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Rencana Prioritas AI',
                      style:
                          TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
                    ),
                    const SizedBox(height: 12),
                    MarkdownLiteText(text: plan, fontSize: 14),
                  ],
                ),
              ),
            ),
          );
        },
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  void _showTimelineSheet() {
    final today = todayYmd();
    final tomorrow = todayYmd(DateTime.now().add(const Duration(days: 1)));
    final active = widget.controller.tasks.where((t) => !t.done).toList();
    final overdue = active
        .where((t) => t.due.isNotEmpty && t.due.compareTo(today) < 0)
        .toList();
    final dueToday = active.where((t) => t.due == today).toList();
    final dueTomorrow = active.where((t) => t.due == tomorrow).toList();
    final later = active
        .where((t) => t.due.isNotEmpty && t.due.compareTo(tomorrow) > 0)
        .toList();
    final noDate = active.where((t) => t.due.isEmpty).toList();

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        final dark = Theme.of(context).brightness == Brightness.dark;
        Widget section(String label, List<StudyTask> items, Color color) {
          if (items.isEmpty) return const SizedBox.shrink();
          return Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label,
                    style: TextStyle(
                        color: color,
                        fontWeight: FontWeight.w800,
                        fontSize: 12.5)),
                const SizedBox(height: 6),
                ...items.map((t) => Padding(
                      padding: const EdgeInsets.only(bottom: 5),
                      child: Row(
                        children: [
                          Icon(Icons.circle, size: 7, color: color),
                          const SizedBox(width: 8),
                          Expanded(
                              child: Text(t.title,
                                  style: const TextStyle(fontSize: 12.5))),
                          if (t.dueTime.isNotEmpty)
                            Text(t.dueTime,
                                style: const TextStyle(
                                    color: AppColors.muted, fontSize: 11)),
                        ],
                      ),
                    )),
              ],
            ),
          );
        }

        return Container(
          constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * 0.78),
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          decoration: BoxDecoration(
            color: dark ? AppColors.surface : Colors.white,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: SafeArea(
            top: false,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Timeline Jadwal',
                      style:
                          TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
                  const SizedBox(height: 12),
                  section('Terlambat', overdue, AppColors.rose),
                  section('Hari Ini', dueToday, AppColors.indigo),
                  section('Besok', dueTomorrow, AppColors.sky),
                  section('Mendatang', later, AppColors.mint),
                  section('Tanpa Tanggal', noDate, AppColors.muted),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> showTaskEditor([StudyTask? existing]) async {
    final result = await showModalBottomSheet<StudyTask>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _TaskEditorSheet(existing: existing),
    );
    if (result == null || !mounted) return;
    if (existing == null) {
      await widget.controller.addTask(result);
    } else {
      await widget.controller.updateTask(result);
    }
  }

  @override
  Widget build(BuildContext context) {
    final query = _search.trim().toLowerCase();
    final visible = widget.controller.tasks.where((task) {
      if (_filter == 1 && task.done) return false;
      if (_filter == 2 && !task.done) return false;
      if (_filter == 3 && !task.isRecurring) return false;
      if (query.isNotEmpty) {
        final hay =
            '${task.title} ${task.category} ${task.tag} ${task.priority}'
                .toLowerCase();
        if (!hay.contains(query)) return false;
      }
      return true;
    }).toList();

    return Stack(
      children: [
        CustomScrollView(
          controller: _scrollController,
          physics: kAppScrollPhysics,
          key: const PageStorageKey('todo-list'),
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 6, 18, 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'To-Do & Jadwal',
                                style: Theme.of(context)
                                    .textTheme
                                    .titleLarge
                                    ?.copyWith(fontWeight: FontWeight.w900),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                '${widget.controller.pendingTasksCount} aktif • ${widget.controller.recurringTasksCount} berulang',
                                style: const TextStyle(
                                    color: AppColors.muted, fontSize: 11),
                              ),
                            ],
                          ),
                        ),
                        if (widget.controller.completedTasksCount > 0)
                          IconButton(
                            onPressed: () async {
                              await widget.controller.clearCompletedTasks();
                              if (!context.mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                    content:
                                        Text('Tugas selesai dibersihkan.')),
                              );
                            },
                            tooltip: 'Hapus selesai',
                            icon: const Icon(Icons.cleaning_services_outlined,
                                size: 19, color: AppColors.muted),
                          ),
                        MagneticButton(
                          child: FilledButton.icon(
                            onPressed: () => showTaskEditor(),
                            icon: const Icon(Icons.add_rounded, size: 17),
                            label: const Text('Tugas'),
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.indigo,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 13, vertical: 10),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 9),
                    SingleChildScrollView(
                      physics: kAppScrollPhysics,
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          ActionChip(
                            avatar: const Icon(Icons.auto_awesome_rounded,
                                size: 14, color: AppColors.indigo),
                            label: const Text('Pecah Target AI',
                                style: TextStyle(fontSize: 10.5)),
                            onPressed: widget.controller.todoAiBusy
                                ? null
                                : _showAiBreakdownDialog,
                          ),
                          const SizedBox(width: 7),
                          ActionChip(
                            avatar: const Icon(Icons.sort_rounded,
                                size: 14, color: AppColors.mint),
                            label: const Text('Prioritas AI',
                                style: TextStyle(fontSize: 10.5)),
                            onPressed: widget.controller.todoAiBusy
                                ? null
                                : _showAiPlanSheet,
                          ),
                          const SizedBox(width: 7),
                          ActionChip(
                            avatar: const Icon(Icons.timeline_rounded,
                                size: 14, color: AppColors.sky),
                            label: const Text('Timeline',
                                style: TextStyle(fontSize: 10.5)),
                            onPressed: _showTimelineSheet,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            SliverPersistentHeader(
              pinned: true,
              delegate: StickyBlurHeaderDelegate(
                height: 112,
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 10),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      onChanged: (v) => setState(() => _search = v),
                      decoration: InputDecoration(
                        hintText: 'Cari tugas, kategori, atau tag...',
                        hintStyle: const TextStyle(
                            color: AppColors.muted, fontSize: 11.5),
                        prefixIcon: const Icon(Icons.search_rounded, size: 19),
                        fillColor: Theme.of(context).cardColor,
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 10),
                      ),
                    ),
                    SingleChildScrollView(
                      physics: kAppScrollPhysics,
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          _FilterPill(
                            label: 'Semua',
                            active: _filter == 0,
                            onTap: () => setState(() => _filter = 0),
                          ),
                          const SizedBox(width: 7),
                          _FilterPill(
                            label: 'Aktif',
                            active: _filter == 1,
                            onTap: () => setState(() => _filter = 1),
                          ),
                          const SizedBox(width: 7),
                          _FilterPill(
                            label: 'Selesai',
                            active: _filter == 2,
                            onTap: () => setState(() => _filter = 2),
                          ),
                          const SizedBox(width: 7),
                          _FilterPill(
                            label: 'Berulang',
                            active: _filter == 3,
                            onTap: () => setState(() => _filter = 3),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (visible.isEmpty)
              const SliverFillRemaining(
                hasScrollBody: false,
                child: EmptyStateView(
                  icon: Icons.done_all_rounded,
                  title: 'Tidak ada tugas',
                  subtitle: 'Tambah tugas baru atau ubah filter pencarianmu.',
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(18, 6, 18, 84),
                sliver: SliverList.separated(
                  itemCount: visible.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 9),
                  itemBuilder: (context, index) {
                    final task = visible[index];
                    return ScrollRevealItem(
                      key: ValueKey('task_${task.id}'),
                      index: index,
                      child: _TaskCard(
                        task: task,
                        onToggle: () async {
                          final spawned =
                              await widget.controller.toggleTask(task);
                          if (spawned && context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  'Tugas berikutnya (${repeatLabel(task.repeat)}) otomatis dijadwalkan!',
                                ),
                              ),
                            );
                          }
                        },
                        onEdit: () => showTaskEditor(task),
                        onDelete: () => widget.controller.deleteTask(task.id),
                        onFocus: () {
                          widget.controller.startFocusForTask(task.title);
                          widget.onStartFocus?.call();
                        },
                        onToggleSubTask: (sub) =>
                            widget.controller.toggleSubTask(task, sub),
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
        Positioned(
          right: 18,
          bottom: 18,
          child: BackToTopButton(
            controller: _scrollController,
            threshold: 260,
            heroTag: 'todo-back-to-top',
          ),
        ),
      ],
    );
  }
}

Future<void> openQuickAddTaskSheet(
  BuildContext context,
  StudyController controller,
) async {
  final result = await showModalBottomSheet<StudyTask>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => const _TaskEditorSheet(),
  );
  if (result != null) {
    await controller.addTask(result);
  }
}

class _FilterPill extends StatelessWidget {
  const _FilterPill({
    required this.label,
    required this.active,
    required this.onTap,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Material(
      color: active ? AppColors.indigo : Theme.of(context).cardColor,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: active
                  ? AppColors.indigo
                  : (dark ? AppColors.line : AppColors.lightBorder),
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: active ? Colors.white : AppColors.muted,
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}

class _TaskCard extends StatelessWidget {
  const _TaskCard({
    required this.task,
    required this.onToggle,
    required this.onEdit,
    required this.onDelete,
    required this.onFocus,
    required this.onToggleSubTask,
  });

  final StudyTask task;
  final VoidCallback onToggle;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback onFocus;
  final ValueChanged<SubTask> onToggleSubTask;

  @override
  Widget build(BuildContext context) {
    final categoryColor = switch (task.category) {
      'Coding' => AppColors.sky,
      'Proyek' => AppColors.amber,
      'Pribadi' => AppColors.violet,
      _ => AppColors.indigo,
    };
    final priorityColor = switch (task.priority) {
      'Tinggi' => AppColors.rose,
      'Rendah' => AppColors.mint,
      _ => AppColors.amber,
    };

    return AppCard(
      padding: const EdgeInsets.fromLTRB(13, 12, 8, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: InkWell(
                  onTap: onToggle,
                  customBorder: const CircleBorder(),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      color: task.done ? AppColors.mint : Colors.transparent,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: task.done
                            ? AppColors.mint
                            : const Color(0xFF68768C),
                        width: 1.5,
                      ),
                    ),
                    child: task.done
                        ? const Icon(Icons.check_rounded,
                            size: 14, color: Color(0xFF10241D))
                        : null,
                  ),
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      task.title,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: task.done
                            ? AppColors.muted
                            : Theme.of(context).colorScheme.onSurface,
                        decoration: task.done
                            ? TextDecoration.lineThrough
                            : TextDecoration.none,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 5,
                      children: [
                        TinyTag(label: task.category, color: categoryColor),
                        TinyTag(label: task.priority, color: priorityColor),
                        if (task.tag.trim().isNotEmpty)
                          TinyTag(
                            label: '#${task.tag.trim()}',
                            color: AppColors.violet,
                          ),
                        if (task.isRecurring)
                          TinyTag(
                            label: repeatLabel(task.repeat),
                            color: AppColors.mint,
                            icon: Icons.repeat_rounded,
                          ),
                        if (task.due.isNotEmpty)
                          TinyTag(
                            label: task.dueTime.isNotEmpty
                                ? '${task.due} ${task.dueTime}'
                                : task.due,
                            color: AppColors.sky,
                            icon: Icons.event_rounded,
                          ),
                        if (task.estimate.isNotEmpty)
                          TinyTag(
                            label: task.estimate,
                            color: AppColors.muted,
                            icon: Icons.schedule_rounded,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                icon: const Icon(Icons.more_vert_rounded,
                    size: 18, color: AppColors.muted),
                onSelected: (value) {
                  if (value == 'focus') onFocus();
                  if (value == 'edit') onEdit();
                  if (value == 'delete') onDelete();
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'focus', child: Text('Mulai Fokus')),
                  PopupMenuItem(value: 'edit', child: Text('Edit')),
                  PopupMenuItem(value: 'delete', child: Text('Hapus')),
                ],
              ),
            ],
          ),
          if (task.subtasks.isNotEmpty) ...[
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.only(left: 33, right: 8),
              child: Column(
                children: task.subtasks.map((sub) {
                  return InkWell(
                    onTap: () => onToggleSubTask(sub),
                    borderRadius: BorderRadius.circular(8),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        children: [
                          Icon(
                            sub.done
                                ? Icons.check_box_rounded
                                : Icons.check_box_outline_blank_rounded,
                            size: 16,
                            color: sub.done ? AppColors.mint : AppColors.muted,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              sub.title,
                              style: TextStyle(
                                fontSize: 11,
                                color: sub.done
                                    ? AppColors.muted
                                    : Theme.of(context).colorScheme.onSurface,
                                decoration: sub.done
                                    ? TextDecoration.lineThrough
                                    : TextDecoration.none,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _TaskEditorSheet extends StatefulWidget {
  const _TaskEditorSheet({this.existing});

  final StudyTask? existing;

  @override
  State<_TaskEditorSheet> createState() => _TaskEditorSheetState();
}

class _TaskEditorSheetState extends State<_TaskEditorSheet> {
  late final TextEditingController _titleCtrl;
  late final TextEditingController _tagCtrl;
  late final TextEditingController _estimateCtrl;
  final _subtaskCtrl = TextEditingController();

  late String _category;
  late String _priority;
  late String _repeat;
  late String _due;
  late String _dueTime;
  late List<SubTask> _subtasks;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _titleCtrl = TextEditingController(text: e?.title ?? '');
    _tagCtrl = TextEditingController(text: e?.tag ?? '');
    _estimateCtrl = TextEditingController(text: e?.estimate ?? '');
    _category = e?.category ?? 'Belajar';
    _priority = e?.priority ?? 'Sedang';
    _repeat = e?.repeat ?? 'none';
    _due = e?.due ?? '';
    _dueTime = e?.dueTime ?? '';
    _subtasks = e?.subtasks
            .map((s) => SubTask(id: s.id, title: s.title, done: s.done))
            .toList() ??
        [];
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _tagCtrl.dispose();
    _estimateCtrl.dispose();
    _subtaskCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final initial = parseYmd(_due) ?? DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2024),
      lastDate: DateTime(2035),
    );
    if (picked != null) {
      setState(() => _due = todayYmd(picked));
    }
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.now(),
    );
    if (picked != null) {
      final hh = picked.hour.toString().padLeft(2, '0');
      final mm = picked.minute.toString().padLeft(2, '0');
      setState(() => _dueTime = '$hh:$mm');
    }
  }

  void _addSubtask() {
    final text = _subtaskCtrl.text.trim();
    if (text.isEmpty) return;
    setState(() {
      _subtasks.add(SubTask(id: generateStudyId(), title: text));
      _subtaskCtrl.clear();
    });
  }

  void _save() {
    final title = _titleCtrl.text.trim();
    if (title.isEmpty) return;
    final task = StudyTask(
      id: widget.existing?.id ?? generateStudyId(),
      title: title,
      category: _category,
      priority: _priority,
      tag: _tagCtrl.text.trim(),
      estimate: _estimateCtrl.text.trim(),
      repeat: _repeat,
      due: _due,
      dueTime: _dueTime,
      done: widget.existing?.done ?? false,
      subtasks: _subtasks,
    );
    Navigator.of(context).pop(task);
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding:
          EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.9,
        ),
        decoration: BoxDecoration(
          color: dark ? AppColors.surface : Colors.white,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(25)),
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.muted.withValues(alpha: 0.35),
                      borderRadius: BorderRadius.circular(5),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  widget.existing == null ? 'Tambah Tugas Baru' : 'Edit Tugas',
                  style: const TextStyle(
                      fontSize: 17, fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _titleCtrl,
                  autofocus: widget.existing == null,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    hintText: 'Apa yang ingin kamu selesaikan?',
                    prefixIcon: Icon(Icons.edit_note_rounded, size: 20),
                  ),
                ),
                const SizedBox(height: 11),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: SmoothDropdown<String>(
                        label: 'Kategori',
                        value: _category,
                        items: const [
                          'Belajar',
                          'Coding',
                          'Proyek',
                          'Pribadi',
                          'Umum'
                        ],
                        onChanged: (v) => setState(() => _category = v),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: SmoothDropdown<String>(
                        label: 'Prioritas',
                        value: _priority,
                        items: const ['Tinggi', 'Sedang', 'Rendah'],
                        onChanged: (v) => setState(() => _priority = v),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 11),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: SmoothDropdown<String>(
                        label: 'Jadwal berulang',
                        value: _repeat,
                        items: const ['none', 'daily', 'weekly', 'monthly'],
                        itemLabel: (v) => switch (v) {
                          'daily' => 'Harian',
                          'weekly' => 'Mingguan',
                          'monthly' => 'Bulanan',
                          _ => 'Sekali saja',
                        },
                        onChanged: (v) => setState(() => _repeat = v),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _tagCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Label / Tag',
                          hintText: 'mis. uts',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 11),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _pickDate,
                        icon: const Icon(Icons.event_rounded, size: 16),
                        label: Text(
                          _due.isEmpty ? 'Pilih tanggal' : _due,
                          style: const TextStyle(fontSize: 11),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _pickTime,
                        icon: const Icon(Icons.access_time_rounded, size: 16),
                        label: Text(
                          _dueTime.isEmpty ? 'Pilih jam' : _dueTime,
                          style: const TextStyle(fontSize: 11),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 11),
                TextField(
                  controller: _estimateCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Estimasi waktu (opsional)',
                    hintText: 'mis. 30m, 1j',
                  ),
                ),
                const SizedBox(height: 14),
                const Text(
                  'Sub-tugas',
                  style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _subtaskCtrl,
                        onSubmitted: (_) => _addSubtask(),
                        decoration: const InputDecoration(
                          hintText: 'Tambah langkah kecil...',
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.filledTonal(
                      onPressed: _addSubtask,
                      icon: const Icon(Icons.add_rounded),
                    ),
                  ],
                ),
                if (_subtasks.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  ..._subtasks.map(
                    (s) => ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.subdirectory_arrow_right_rounded,
                          size: 16, color: AppColors.muted),
                      title: Text(s.title, style: const TextStyle(fontSize: 12)),
                      trailing: IconButton(
                        icon: const Icon(Icons.close_rounded, size: 16),
                        onPressed: () =>
                            setState(() => _subtasks.remove(s)),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: MagneticButton(
                    child: FilledButton(
                      onPressed: _save,
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.indigo,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(double.infinity, 46),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(13),
                        ),
                      ),
                      child: Text(
                        widget.existing == null
                            ? 'Simpan Tugas'
                            : 'Simpan Perubahan',
                        style: const TextStyle(
                            fontSize: 12, fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../models/study_models.dart';
import '../state/study_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';
import '../widgets/motion.dart';

class ToolsHubScreen extends StatefulWidget {
  const ToolsHubScreen({required this.controller, super.key});

  final StudyController controller;

  @override
  State<ToolsHubScreen> createState() => _ToolsHubScreenState();
}

class _ToolsHubScreenState extends State<ToolsHubScreen> {
  final _scrollController = ScrollController();

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _open(BuildContext context, Widget page) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    return Scaffold(
      floatingActionButton: BackToTopButton(
        controller: _scrollController,
        threshold: 260,
        heroTag: 'tools-back-to-top',
      ),
      body: ListenableBuilder(
        listenable: c,
        builder: (context, _) {
          final items = <(IconData, String, String, Color, VoidCallback)>[
            (
              Icons.insights_rounded,
              'Analitik Belajar',
              'Progres tugas, target, fokus & streak',
              AppColors.indigo,
              () => _open(context, _AnalyticsPage(controller: c)),
            ),
            (
              Icons.flag_rounded,
              'Target Belajar (Goals)',
              '${c.completedGoalsCount}/${c.extra.goals.length} tercapai',
              AppColors.mint,
              () => _open(context, _GoalsPage(controller: c)),
            ),
            (
              Icons.quiz_rounded,
              'Exam Mode (Simulasi Ujian)',
              '${c.extra.questions.length} soal • timer & koreksi otomatis',
              AppColors.amber,
              () => _open(context, _ExamModePage(controller: c)),
            ),
            (
              Icons.hourglass_bottom_rounded,
              'Countdown Ujian & Deadline',
              c.nearestCountdown != null
                  ? 'Terdekat: H-${c.nearestCountdown!.daysRemaining} ${c.nearestCountdown!.title}'
                  : 'Belum ada countdown aktif',
              AppColors.rose,
              () => _open(context, _CountdownPage(controller: c)),
            ),
            (
              Icons.local_fire_department_rounded,
              'Habit Tracker (7 Hari)',
              '${c.extra.habits.length} kebiasaan aktif',
              AppColors.amber,
              () => _open(context, _HabitsPage(controller: c)),
            ),
            (
              Icons.school_rounded,
              'Kalkulator IPK & IPS',
              c.extra.gpaCourses.isEmpty
                  ? 'Hitung IPK dari SKS & nilai huruf'
                  : 'IPK: ${c.gpaValue.toStringAsFixed(2)} • ${c.totalSks} SKS (${c.gpaLabel})',
              AppColors.sky,
              () => _open(context, _GpaPage(controller: c)),
            ),
            (
              Icons.self_improvement_rounded,
              'Latihan Napas Fokus',
              'Box Breathing 4-4-4-4 & Rileks 4-7-8',
              AppColors.mint,
              () => _open(context, const _BreathingPage()),
            ),
            (
              Icons.calendar_view_day_rounded,
              'Study Planner',
              'Susun blok waktu belajar 30–120 menit',
              AppColors.indigo,
              () => _open(context, _StudyPlannerPage(controller: c)),
            ),
            (
              Icons.bolt_rounded,
              'Quick Capture Ide',
              '${c.extra.quick.length} ide cepat tersimpan',
              AppColors.violet,
              () => _open(context, _QuickCapturePage(controller: c)),
            ),
            (
              Icons.search_rounded,
              'Global Search',
              'Cari di semua tugas, catatan, flashcard & lainnya',
              AppColors.sky,
              () => _open(context, GlobalSearchScreen(controller: c)),
            ),
            (
              Icons.backup_rounded,
              'Backup & Restore JSON',
              'Ekspor atau pulihkan seluruh data lokal',
              AppColors.muted,
              () => _open(context, _BackupPage(controller: c)),
            ),
          ];

          return CustomScrollView(
            controller: _scrollController,
            physics: kAppScrollPhysics,
            slivers: [
              SliverAppBar(
                pinned: true,
                elevation: 0,
                scrolledUnderElevation: 2,
                backgroundColor: Theme.of(context)
                    .scaffoldBackgroundColor
                    .withValues(alpha: 0.92),
                title: const Text(
                  'Pusat Fitur',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(18, 6, 18, 84),
                sliver: SliverList.separated(
                  itemCount: items.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (context, i) {
                    final item = items[i];
                    return ScrollRevealItem(
                      index: i,
                      child: AppCard(
                        onTap: item.$5,
                        padding: const EdgeInsets.all(14),
                        child: Row(
                          children: [
                            Container(
                              width: 42,
                              height: 42,
                              decoration: BoxDecoration(
                                color: item.$4.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(13),
                              ),
                              child: Icon(item.$1, color: item.$4, size: 21),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    item.$2,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    item.$3,
                                    style: const TextStyle(
                                      color: AppColors.muted,
                                      fontSize: 10.5,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),
                            const Icon(Icons.chevron_right_rounded,
                                color: AppColors.muted),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

// ---------------- 1. ANALITIK ----------------

class _AnalyticsPage extends StatelessWidget {
  const _AnalyticsPage({required this.controller});
  final StudyController controller;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final totalTodos = c.tasks.length;
    final todoPct =
        totalTodos == 0 ? 0.0 : c.completedTasksCount / totalTodos;
    final totalGoals = c.extra.goals.length;
    final goalPct = totalGoals == 0 ? 0.0 : c.completedGoalsCount / totalGoals;
    final today = todayYmd();
    final habitsDoneToday =
        c.extra.habits.where((h) => h.isDoneOn(today)).length;

    return Scaffold(
      appBar: AppBar(title: const Text('Analitik Belajar')),
      body: ListenableBuilder(
        listenable: c,
        builder: (context, _) => SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 6, 18, 28),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: _MetricCard(
                      label: 'Streak Belajar',
                      value: '${c.studyStreakDays} hari',
                      color: AppColors.amber,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _MetricCard(
                      label: 'Fokus Hari Ini',
                      value: '${c.todayFocusMinutes} mnt',
                      color: AppColors.indigo,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: _MetricCard(
                      label: 'Habit Hari Ini',
                      value: '$habitsDoneToday/${c.extra.habits.length}',
                      color: AppColors.mint,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _MetricCard(
                      label: 'IPK Sementara',
                      value: c.gpaValue.toStringAsFixed(2),
                      color: AppColors.sky,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              AppCard(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Progres To-Do',
                            style: TextStyle(fontWeight: FontWeight.w700)),
                        Text(
                          '${c.completedTasksCount}/$totalTodos (${(todoPct * 100).round()}%)',
                          style: const TextStyle(
                              color: AppColors.mint,
                              fontWeight: FontWeight.w700,
                              fontSize: 12),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    LinearProgressIndicator(
                      value: todoPct,
                      minHeight: 8,
                      borderRadius: BorderRadius.circular(8),
                      color: AppColors.mint,
                    ),
                    const SizedBox(height: 18),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Progres Target (Goals)',
                            style: TextStyle(fontWeight: FontWeight.w700)),
                        Text(
                          '${c.completedGoalsCount}/$totalGoals (${(goalPct * 100).round()}%)',
                          style: const TextStyle(
                              color: AppColors.indigo,
                              fontWeight: FontWeight.w700,
                              fontSize: 12),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    LinearProgressIndicator(
                      value: goalPct,
                      minHeight: 8,
                      borderRadius: BorderRadius.circular(8),
                      color: AppColors.indigo,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              AppCard(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Ringkasan Koleksi',
                        style: TextStyle(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 10),
                    _KVRow('Catatan Belajar', '${c.notes.length}'),
                    _KVRow('Flashcard', '${c.flashcards.length}'),
                    _KVRow('Snippet Kode', '${c.snippets.length}'),
                    _KVRow('Soal Exam Mode', '${c.extra.questions.length}'),
                    _KVRow('Workspace Coding', '${c.extra.workspaces.length}'),
                    _KVRow('Paket Belajar', '${c.extra.studyPacks.length}'),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: const TextStyle(color: AppColors.muted, fontSize: 11)),
          const SizedBox(height: 8),
          Text(
            value,
            style: TextStyle(
              color: color,
              fontSize: 21,
              fontWeight: FontWeight.w900,
            ),
          ),
        ],
      ),
    );
  }
}

class _KVRow extends StatelessWidget {
  const _KVRow(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(color: AppColors.muted, fontSize: 12)),
          Text(value, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5)),
        ],
      ),
    );
  }
}

// ---------------- 2. TARGET (GOALS) ----------------

class _GoalsPage extends StatefulWidget {
  const _GoalsPage({required this.controller});
  final StudyController controller;

  @override
  State<_GoalsPage> createState() => _GoalsPageState();
}

class _GoalsPageState extends State<_GoalsPage> {
  final _ctrl = TextEditingController();
  String _cat = 'Belajar';

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    if (_ctrl.text.trim().isEmpty) return;
    await widget.controller.addGoal(_ctrl.text, _cat);
    _ctrl.clear();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    return Scaffold(
      appBar: AppBar(title: const Text('Target Belajar (Goals)')),
      body: ListenableBuilder(
        listenable: c,
        builder: (context, _) {
          final total = c.extra.goals.length;
          final pct = total == 0 ? 0.0 : c.completedGoalsCount / total;
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 6, 18, 12),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _ctrl,
                            onSubmitted: (_) => _add(),
                            decoration: const InputDecoration(
                              hintText: 'Tulis target belajarmu...',
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilledButton(
                          onPressed: _add,
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.indigo,
                            foregroundColor: Colors.white,
                          ),
                          child: const Text('Tambah'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: ['Belajar', 'Coding', 'Ujian', 'Pribadi']
                          .map((cat) => Padding(
                                padding: const EdgeInsets.only(right: 6),
                                child: ChoiceChip(
                                  label: Text(cat,
                                      style: const TextStyle(fontSize: 10.5)),
                                  selected: _cat == cat,
                                  onSelected: (_) =>
                                      setState(() => _cat = cat),
                                ),
                              ))
                          .toList(),
                    ),
                    const SizedBox(height: 8),
                    LinearProgressIndicator(
                      value: pct,
                      minHeight: 7,
                      borderRadius: BorderRadius.circular(8),
                      color: AppColors.mint,
                    ),
                  ],
                ),
              ),
              Expanded(
                child: c.extra.goals.isEmpty
                    ? const EmptyStateView(
                        icon: Icons.flag_outlined,
                        title: 'Belum ada target',
                        subtitle: 'Tambahkan target semester atau minggu ini.',
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(18, 0, 18, 28),
                        itemCount: c.extra.goals.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 9),
                        itemBuilder: (context, i) {
                          final g = c.extra.goals[i];
                          return AppCard(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 10),
                            child: Row(
                              children: [
                                Checkbox(
                                  value: g.done,
                                  onChanged: (_) => c.toggleGoal(g),
                                ),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        g.text,
                                        style: TextStyle(
                                          fontWeight: FontWeight.w700,
                                          decoration: g.done
                                              ? TextDecoration.lineThrough
                                              : null,
                                          color: g.done ? AppColors.muted : null,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      TinyTag(
                                        label: g.cat,
                                        color: AppColors.indigo,
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.delete_outline_rounded,
                                      size: 18, color: AppColors.muted),
                                  onPressed: () => c.deleteGoal(g.id),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}

// ---------------- 3. EXAM MODE ----------------

class _ExamModePage extends StatefulWidget {
  const _ExamModePage({required this.controller});
  final StudyController controller;

  @override
  State<_ExamModePage> createState() => _ExamModePageState();
}

class _ExamModePageState extends State<_ExamModePage> {
  final _qCtrl = TextEditingController();
  final _aCtrl = TextEditingController();
  final _minutesCtrl = TextEditingController(text: '20');
  Timer? _timer;
  int _secondsLeft = 20 * 60;
  bool _running = false;
  bool _submitted = false;

  @override
  void dispose() {
    _timer?.cancel();
    _qCtrl.dispose();
    _aCtrl.dispose();
    _minutesCtrl.dispose();
    super.dispose();
  }

  void _toggleTimer() {
    if (_running) {
      _timer?.cancel();
      setState(() => _running = false);
      return;
    }
    setState(() => _running = true);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (_secondsLeft <= 1) {
        t.cancel();
        setState(() {
          _secondsLeft = 0;
          _running = false;
          _submitted = true;
        });
      } else {
        setState(() => _secondsLeft--);
      }
    });
  }

  void _reset() {
    _timer?.cancel();
    final mins = int.tryParse(_minutesCtrl.text) ?? 20;
    setState(() {
      _secondsLeft = mins.clamp(1, 180) * 60;
      _running = false;
      _submitted = false;
    });
    widget.controller.clearExamAnswers();
  }

  String _fmt(int s) {
    final m = (s ~/ 60).toString().padLeft(2, '0');
    final r = (s % 60).toString().padLeft(2, '0');
    return '$m:$r';
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    return Scaffold(
      appBar: AppBar(title: const Text('Exam Mode — Simulasi Ujian')),
      body: ListenableBuilder(
        listenable: c,
        builder: (context, _) {
          final qs = c.extra.questions;
          var correct = 0;
          if (_submitted) {
            for (final q in qs) {
              final userAns =
                  (c.extra.answers[q.id] ?? '').trim().toLowerCase();
              if (userAns.isNotEmpty &&
                  (userAns == q.a.trim().toLowerCase() ||
                      q.a.trim().toLowerCase().contains(userAns))) {
                correct++;
              }
            }
          }

          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 6, 18, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppCard(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Text(
                            _fmt(_secondsLeft),
                            style: const TextStyle(
                              fontSize: 28,
                              fontWeight: FontWeight.w900,
                              color: AppColors.indigo,
                            ),
                          ),
                          const SizedBox(width: 10),
                          TinyTag(
                            label: '${qs.length} soal',
                            color: AppColors.sky,
                          ),
                          const Spacer(),
                          SizedBox(
                            width: 64,
                            child: TextField(
                              controller: _minutesCtrl,
                              keyboardType: TextInputType.number,
                              textAlign: TextAlign.center,
                              decoration: const InputDecoration(
                                labelText: 'Mnt',
                                contentPadding: EdgeInsets.all(6),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          FilledButton.icon(
                            onPressed: _toggleTimer,
                            icon: Icon(
                                _running
                                    ? Icons.pause_rounded
                                    : Icons.play_arrow_rounded,
                                size: 17),
                            label: Text(_running ? 'Jeda' : 'Mulai'),
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.indigo,
                              foregroundColor: Colors.white,
                            ),
                          ),
                          FilledButton.tonalIcon(
                            onPressed: () {
                              _timer?.cancel();
                              setState(() {
                                _running = false;
                                _submitted = true;
                              });
                            },
                            icon: const Icon(Icons.check_rounded, size: 17),
                            label: const Text('Selesai'),
                          ),
                          OutlinedButton.icon(
                            onPressed: _reset,
                            icon: const Icon(Icons.refresh_rounded, size: 16),
                            label: const Text('Reset'),
                          ),
                        ],
                      ),
                      if (_submitted && qs.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Text(
                          'Skor: $correct / ${qs.length} (${((correct / qs.length) * 100).round()}%)',
                          style: const TextStyle(
                            color: AppColors.mint,
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                AppCard(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    children: [
                      TextField(
                        controller: _qCtrl,
                        decoration:
                            const InputDecoration(hintText: 'Tulis pertanyaan...'),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _aCtrl,
                        decoration: const InputDecoration(
                            hintText: 'Kunci jawaban singkat...'),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          FilledButton.icon(
                            onPressed: () async {
                              if (_qCtrl.text.trim().isEmpty ||
                                  _aCtrl.text.trim().isEmpty) {
                                return;
                              }
                              await c.addExamQuestion(_qCtrl.text, _aCtrl.text);
                              _qCtrl.clear();
                              _aCtrl.clear();
                            },
                            icon: const Icon(Icons.add_rounded, size: 16),
                            label: const Text('Tambah Soal'),
                          ),
                          OutlinedButton.icon(
                            onPressed: () async {
                              final added = await c.importExamFromFlashcards();
                              if (!context.mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                      '$added soal diimpor dari Flashcard!'),
                                ),
                              );
                            },
                            icon: const Icon(Icons.style_outlined, size: 16),
                            label: const Text('Impor Flashcard'),
                          ),
                          OutlinedButton.icon(
                            onPressed: c.shuffleExamQuestions,
                            icon: const Icon(Icons.shuffle_rounded, size: 16),
                            label: const Text('Acak'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                ...qs.asMap().entries.map((entry) {
                  final idx = entry.key;
                  final q = entry.value;
                  final ans = c.extra.answers[q.id] ?? '';
                  final isRight = _submitted &&
                      ans.trim().isNotEmpty &&
                      (ans.trim().toLowerCase() == q.a.trim().toLowerCase() ||
                          q.a.trim().toLowerCase().contains(ans.trim().toLowerCase()));
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: AppCard(
                      padding: const EdgeInsets.all(14),
                      borderColor: _submitted
                          ? (isRight ? AppColors.mint : AppColors.rose)
                          : null,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '${idx + 1}. ${q.q}',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13),
                                ),
                              ),
                              IconButton(
                                icon: const Icon(Icons.delete_outline_rounded,
                                    size: 17, color: AppColors.muted),
                                onPressed: () => c.deleteExamQuestion(q.id),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          TextFormField(
                            key: ValueKey('exam_${q.id}_${_submitted ? 1 : 0}'),
                            initialValue: ans,
                            onChanged: (v) => c.saveExamAnswer(q.id, v),
                            decoration: const InputDecoration(
                              hintText: 'Tulis jawabanmu...',
                            ),
                          ),
                          if (_submitted) ...[
                            const SizedBox(height: 6),
                            Text(
                              'Kunci: ${q.a}',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color:
                                    isRight ? AppColors.mint : AppColors.amber,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  );
                }),
              ],
            ),
          );
        },
      ),
    );
  }
}

// ---------------- 4. COUNTDOWN ----------------

class _CountdownPage extends StatefulWidget {
  const _CountdownPage({required this.controller});
  final StudyController controller;

  @override
  State<_CountdownPage> createState() => _CountdownPageState();
}

class _CountdownPageState extends State<_CountdownPage> {
  final _titleCtrl = TextEditingController();
  String _date = todayYmd(DateTime.now().add(const Duration(days: 7)));

  @override
  void dispose() {
    _titleCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: parseYmd(_date) ?? DateTime.now(),
      firstDate: DateTime(2024),
      lastDate: DateTime(2035),
    );
    if (picked != null) setState(() => _date = todayYmd(picked));
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    return Scaffold(
      appBar: AppBar(title: const Text('Countdown Ujian & Deadline')),
      body: ListenableBuilder(
        listenable: c,
        builder: (context, _) => Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 6, 18, 12),
              child: Column(
                children: [
                  TextField(
                    controller: _titleCtrl,
                    decoration: const InputDecoration(
                      hintText: 'Mis. UTS Kalkulus II',
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _pickDate,
                          icon: const Icon(Icons.event_rounded, size: 17),
                          label: Text(_date),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton.icon(
                        onPressed: () async {
                          if (_titleCtrl.text.trim().isEmpty) return;
                          await c.addCountdown(_titleCtrl.text, _date);
                          _titleCtrl.clear();
                        },
                        icon: const Icon(Icons.add_rounded, size: 17),
                        label: const Text('Tambah'),
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.indigo,
                          foregroundColor: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Expanded(
              child: c.extra.countdowns.isEmpty
                  ? const EmptyStateView(
                      icon: Icons.hourglass_empty_rounded,
                      title: 'Belum ada countdown',
                      subtitle: 'Tambahkan jadwal UTS, UAS, atau deadline proyek.',
                      color: AppColors.rose,
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(18, 0, 18, 28),
                      itemCount: c.extra.countdowns.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 9),
                      itemBuilder: (context, i) {
                        final item = c.extra.countdowns[i];
                        final d = item.daysRemaining;
                        final badge = d < 0
                            ? 'Lewat ${-d} hr'
                            : (d == 0 ? 'Hari ini!' : 'H-$d');
                        final color = d <= 3 ? AppColors.rose : AppColors.indigo;
                        return AppCard(
                          padding: const EdgeInsets.all(14),
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 10, vertical: 8),
                                decoration: BoxDecoration(
                                  color: color.withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(11),
                                ),
                                child: Text(
                                  badge,
                                  style: TextStyle(
                                    color: color,
                                    fontWeight: FontWeight.w900,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      item.title,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w800),
                                    ),
                                    Text(
                                      item.date,
                                      style: const TextStyle(
                                          color: AppColors.muted, fontSize: 11),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                icon: const Icon(Icons.delete_outline_rounded,
                                    size: 18, color: AppColors.muted),
                                onPressed: () => c.deleteCountdown(item.id),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------- 5. HABIT TRACKER ----------------

class _HabitsPage extends StatefulWidget {
  const _HabitsPage({required this.controller});
  final StudyController controller;

  @override
  State<_HabitsPage> createState() => _HabitsPageState();
}

class _HabitsPageState extends State<_HabitsPage> {
  final _ctrl = TextEditingController();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final now = DateTime.now();
    final last7 = List.generate(
      7,
      (i) => DateTime(now.year, now.month, now.day - (6 - i)),
    );
    const dayLetters = ['M', 'S', 'S', 'R', 'K', 'J', 'S'];

    return Scaffold(
      appBar: AppBar(title: const Text('Habit Tracker (7 Hari)')),
      body: ListenableBuilder(
        listenable: c,
        builder: (context, _) {
          final today = todayYmd();
          final doneToday =
              c.extra.habits.where((h) => h.isDoneOn(today)).length;
          final pct = c.extra.habits.isEmpty
              ? 0.0
              : doneToday / c.extra.habits.length;
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 6, 18, 12),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _ctrl,
                            decoration: const InputDecoration(
                              hintText: 'Mis. Baca materi 20 menit',
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilledButton(
                          onPressed: () async {
                            if (_ctrl.text.trim().isEmpty) return;
                            await c.addHabit(_ctrl.text);
                            _ctrl.clear();
                          },
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.indigo,
                            foregroundColor: Colors.white,
                          ),
                          child: const Text('Tambah'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Hari ini',
                            style: TextStyle(fontSize: 11, color: AppColors.muted)),
                        Text('$doneToday/${c.extra.habits.length} selesai',
                            style: const TextStyle(
                                fontSize: 11,
                                color: AppColors.mint,
                                fontWeight: FontWeight.w700)),
                      ],
                    ),
                    const SizedBox(height: 6),
                    LinearProgressIndicator(
                      value: pct,
                      minHeight: 7,
                      borderRadius: BorderRadius.circular(8),
                      color: AppColors.mint,
                    ),
                  ],
                ),
              ),
              Expanded(
                child: c.extra.habits.isEmpty
                    ? const EmptyStateView(
                        icon: Icons.local_fire_department_outlined,
                        title: 'Belum ada habit',
                        subtitle: 'Bangun rutinitas belajar harianmu.',
                        color: AppColors.amber,
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(18, 0, 18, 28),
                        itemCount: c.extra.habits.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 10),
                        itemBuilder: (context, i) {
                          final h = c.extra.habits[i];
                          return AppCard(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        h.title,
                                        style: const TextStyle(
                                            fontWeight: FontWeight.w800),
                                      ),
                                    ),
                                    TinyTag(
                                      label: '${h.streak} hari',
                                      color: AppColors.amber,
                                      icon: Icons.local_fire_department_rounded,
                                    ),
                                    IconButton(
                                      visualDensity: VisualDensity.compact,
                                      icon: const Icon(
                                          Icons.delete_outline_rounded,
                                          size: 17,
                                          color: AppColors.muted),
                                      onPressed: () => c.deleteHabit(h.id),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: last7.map((d) {
                                    final key = todayYmd(d);
                                    final done = h.isDoneOn(key);
                                    return InkWell(
                                      onTap: () => c.toggleHabitDay(h, key),
                                      borderRadius: BorderRadius.circular(10),
                                      child: Container(
                                        width: 36,
                                        padding: const EdgeInsets.symmetric(
                                            vertical: 7),
                                        decoration: BoxDecoration(
                                          color: done
                                              ? AppColors.mint
                                              : AppColors.indigo
                                                  .withValues(alpha: 0.1),
                                          borderRadius:
                                              BorderRadius.circular(10),
                                        ),
                                        child: Column(
                                          children: [
                                            Text(
                                              dayLetters[d.weekday % 7],
                                              style: TextStyle(
                                                fontSize: 10,
                                                fontWeight: FontWeight.w800,
                                                color: done
                                                    ? const Color(0xFF0A261B)
                                                    : AppColors.muted,
                                              ),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              '${d.day}',
                                              style: TextStyle(
                                                fontSize: 9.5,
                                                color: done
                                                    ? const Color(0xFF0A261B)
                                                    : AppColors.muted,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    );
                                  }).toList(),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}

// ---------------- 6. KALKULATOR IPK ----------------

class _GpaPage extends StatefulWidget {
  const _GpaPage({required this.controller});
  final StudyController controller;

  @override
  State<_GpaPage> createState() => _GpaPageState();
}

class _GpaPageState extends State<_GpaPage> {
  final _nameCtrl = TextEditingController();
  final _sksCtrl = TextEditingController(text: '3');
  String _grade = 'A';

  static const _grades = <String, double>{
    'A': 4.0,
    'AB': 3.5,
    'B': 3.0,
    'BC': 2.5,
    'C': 2.0,
    'D': 1.0,
    'E': 0.0,
  };

  @override
  void dispose() {
    _nameCtrl.dispose();
    _sksCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    return Scaffold(
      appBar: AppBar(title: const Text('Kalkulator IPK & IPS')),
      body: ListenableBuilder(
        listenable: c,
        builder: (context, _) => Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 6, 18, 12),
              child: Column(
                children: [
                  AppCard(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('IPK Sementara',
                                style: TextStyle(
                                    color: AppColors.muted, fontSize: 11)),
                            Text(
                              c.gpaValue.toStringAsFixed(2),
                              style: const TextStyle(
                                fontSize: 32,
                                fontWeight: FontWeight.w900,
                                color: AppColors.mint,
                              ),
                            ),
                          ],
                        ),
                        const Spacer(),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            TinyTag(
                                label: '${c.totalSks} SKS',
                                color: AppColors.sky),
                            const SizedBox(height: 6),
                            TinyTag(
                                label: c.gpaLabel, color: AppColors.amber),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _nameCtrl,
                    decoration: const InputDecoration(
                      hintText: 'Nama mata kuliah (mis. Struktur Data)',
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      SizedBox(
                        width: 78,
                        child: TextField(
                          controller: _sksCtrl,
                          keyboardType: TextInputType.number,
                          textAlign: TextAlign.center,
                          decoration: const InputDecoration(labelText: 'SKS'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: SmoothDropdown<String>(
                          label: 'Nilai Huruf',
                          value: _grade,
                          items: _grades.keys.toList(),
                          itemLabel: (k) => '$k (${_grades[k]})',
                          onChanged: (v) => setState(() => _grade = v),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        onPressed: () async {
                          if (_nameCtrl.text.trim().isEmpty) return;
                          await c.addGpaCourse(
                            name: _nameCtrl.text,
                            sks: int.tryParse(_sksCtrl.text) ?? 3,
                            gradePoint: _grades[_grade] ?? 4.0,
                            gradeLabel: _grade,
                          );
                          _nameCtrl.clear();
                        },
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.indigo,
                          foregroundColor: Colors.white,
                        ),
                        child: const Text('Tambah'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Expanded(
              child: c.extra.gpaCourses.isEmpty
                  ? const EmptyStateView(
                      icon: Icons.school_outlined,
                      title: 'Belum ada mata kuliah',
                      subtitle: 'Tambahkan SKS dan nilai untuk menghitung IPK.',
                      color: AppColors.sky,
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(18, 0, 18, 28),
                      itemCount: c.extra.gpaCourses.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (context, i) {
                        final course = c.extra.gpaCourses[i];
                        return AppCard(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 11),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(course.name,
                                        style: const TextStyle(
                                            fontWeight: FontWeight.w800)),
                                    Text(
                                      '${course.sks} SKS • Bobot ${course.gradePoint}',
                                      style: const TextStyle(
                                          color: AppColors.muted, fontSize: 11),
                                    ),
                                  ],
                                ),
                              ),
                              TinyTag(
                                  label: course.gradeLabel,
                                  color: AppColors.mint),
                              IconButton(
                                icon: const Icon(Icons.delete_outline_rounded,
                                    size: 18, color: AppColors.muted),
                                onPressed: () => c.deleteGpaCourse(course.id),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------- 7. LATIHAN NAPAS ----------------

class _BreathingPage extends StatefulWidget {
  const _BreathingPage();

  @override
  State<_BreathingPage> createState() => _BreathingPageState();
}

class _BreathingPageState extends State<_BreathingPage> {
  String _mode = 'box'; // 'box' or 'relax'
  bool _running = false;
  int _stepIndex = 0;
  int _count = 0;
  int _cycles = 0;
  Timer? _timer;

  List<(String, int, double)> get _steps => _mode == 'box'
      ? const [
          ('Tarik Napas', 4, 1.0),
          ('Tahan', 4, 1.0),
          ('Hembuskan', 4, 0.62),
          ('Tahan', 4, 0.62),
        ]
      : const [
          ('Tarik Napas', 4, 1.0),
          ('Tahan', 7, 1.0),
          ('Hembuskan', 8, 0.62),
        ];

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _toggle() {
    if (_running) {
      _timer?.cancel();
      setState(() {
        _running = false;
        _count = 0;
        _stepIndex = 0;
      });
      return;
    }
    setState(() {
      _running = true;
      _stepIndex = 0;
      _count = _steps[0].$2;
    });
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      setState(() {
        if (_count > 1) {
          _count--;
        } else {
          final next = (_stepIndex + 1) % _steps.length;
          if (next == 0) _cycles++;
          _stepIndex = next;
          _count = _steps[_stepIndex].$2;
        }
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final phase = _running ? _steps[_stepIndex].$1 : 'Siap';
    final scale = _running ? _steps[_stepIndex].$3 : 0.72;

    return Scaffold(
      appBar: AppBar(title: const Text('Latihan Napas Fokus')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 220,
                height: 220,
                child: Center(
                  child: AnimatedScale(
                    scale: scale,
                    duration: const Duration(milliseconds: 1200),
                    curve: Curves.easeInOut,
                    child: Container(
                      width: 200,
                      height: 200,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          colors: [
                            AppColors.indigo.withValues(alpha: 0.45),
                            AppColors.mint.withValues(alpha: 0.14),
                          ],
                        ),
                        border: Border.all(
                          color: AppColors.indigo.withValues(alpha: 0.6),
                          width: 2,
                        ),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            phase.toUpperCase(),
                            style: const TextStyle(
                              color: AppColors.indigo,
                              fontWeight: FontWeight.w800,
                              fontSize: 12,
                              letterSpacing: 1.2,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            '$_count',
                            style: const TextStyle(
                              fontSize: 42,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'box', label: Text('Box (4-4-4-4)')),
                  ButtonSegment(value: 'relax', label: Text('Rileks (4-7-8)')),
                ],
                selected: {_mode},
                onSelectionChanged: (v) {
                  _timer?.cancel();
                  setState(() {
                    _mode = v.first;
                    _running = false;
                    _count = 0;
                    _stepIndex = 0;
                  });
                },
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _toggle,
                icon: Icon(_running ? Icons.stop_rounded : Icons.play_arrow_rounded),
                label: Text(_running ? 'Hentikan' : 'Mulai Napas'),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.indigo,
                  foregroundColor: Colors.white,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 24, vertical: 13),
                ),
              ),
              const SizedBox(height: 12),
              TinyTag(label: '$_cycles siklus selesai', color: AppColors.mint),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------- 8. STUDY PLANNER ----------------

class _StudyPlannerPage extends StatefulWidget {
  const _StudyPlannerPage({required this.controller});
  final StudyController controller;

  @override
  State<_StudyPlannerPage> createState() => _StudyPlannerPageState();
}

class _StudyPlannerPageState extends State<_StudyPlannerPage> {
  final _topicCtrl = TextEditingController();
  int _duration = 60;
  String _plan = '';

  @override
  void dispose() {
    _topicCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Study Planner')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 6, 18, 28),
        child: Column(
          children: [
            AppCard(
              padding: const EdgeInsets.all(15),
              child: Column(
                children: [
                  TextField(
                    controller: _topicCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Materi / Topik Belajar',
                      hintText: 'Mis. Fisika Gerak Parabola',
                    ),
                  ),
                  const SizedBox(height: 10),
                  SmoothDropdown<int>(
                    label: 'Durasi Sesi',
                    value: _duration,
                    items: const [30, 45, 60, 90, 120],
                    itemLabel: (m) => '$m menit',
                    onChanged: (v) => setState(() => _duration = v),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: () {
                        setState(() {
                          _plan = widget.controller
                              .generateStudyPlan(_topicCtrl.text, _duration);
                        });
                      },
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.indigo,
                        foregroundColor: Colors.white,
                      ),
                      child: const Text('Buat Rencana'),
                    ),
                  ),
                ],
              ),
            ),
            if (_plan.isNotEmpty) ...[
              const SizedBox(height: 12),
              AppCard(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    MarkdownLiteText(text: _plan, fontSize: 13.5),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      children: [
                        OutlinedButton.icon(
                          onPressed: () {
                            Clipboard.setData(ClipboardData(text: _plan));
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Rencana disalin!')),
                            );
                          },
                          icon: const Icon(Icons.copy_rounded, size: 15),
                          label: const Text('Salin'),
                        ),
                        FilledButton.tonalIcon(
                          onPressed: () async {
                            await widget.controller.addTask(
                              StudyTask(
                                id: generateStudyId(),
                                title:
                                    'Sesi belajar: ${_topicCtrl.text.trim().isEmpty ? 'Fokus' : _topicCtrl.text.trim()}',
                                category: 'Belajar',
                                priority: 'Sedang',
                                due: todayYmd(),
                                estimate: '${_duration}m',
                              ),
                            );
                            if (!context.mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                  content: Text('Ditambahkan ke To-Do!')),
                            );
                          },
                          icon: const Icon(Icons.add_task_rounded, size: 16),
                          label: const Text('Jadikan To-Do'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ---------------- 9. QUICK CAPTURE ----------------

class _QuickCapturePage extends StatefulWidget {
  const _QuickCapturePage({required this.controller});
  final StudyController controller;

  @override
  State<_QuickCapturePage> createState() => _QuickCapturePageState();
}

class _QuickCapturePageState extends State<_QuickCapturePage> {
  final _ctrl = TextEditingController();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    return Scaffold(
      appBar: AppBar(title: const Text('Quick Capture Ide')),
      body: ListenableBuilder(
        listenable: c,
        builder: (context, _) => Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 6, 18, 12),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _ctrl,
                      onSubmitted: (_) async {
                        await c.addQuickIdea(_ctrl.text);
                        _ctrl.clear();
                      },
                      decoration: const InputDecoration(
                        hintText: 'Catat ide cepat...',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: () async {
                      await c.addQuickIdea(_ctrl.text);
                      _ctrl.clear();
                    },
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.indigo,
                      foregroundColor: Colors.white,
                    ),
                    child: const Text('Simpan'),
                  ),
                ],
              ),
            ),
            Expanded(
              child: c.extra.quick.isEmpty
                  ? const EmptyStateView(
                      icon: Icons.bolt_outlined,
                      title: 'Belum ada ide cepat',
                      subtitle: 'Tangkap ide sebelum lupa, lalu ubah jadi To-Do.',
                      color: AppColors.violet,
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(18, 0, 18, 28),
                      itemCount: c.extra.quick.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (context, i) {
                        final idea = c.extra.quick[i];
                        return AppCard(
                          padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(idea.text,
                                    style: const TextStyle(fontSize: 13)),
                              ),
                              TextButton.icon(
                                onPressed: () async {
                                  await c.convertIdeaToTask(idea);
                                  if (!context.mounted) return;
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                        content: Text('Ide diubah jadi To-Do!')),
                                  );
                                },
                                icon: const Icon(Icons.add_task_rounded,
                                    size: 15),
                                label: const Text('To-Do',
                                    style: TextStyle(fontSize: 11)),
                              ),
                              IconButton(
                                icon: const Icon(Icons.delete_outline_rounded,
                                    size: 17, color: AppColors.muted),
                                onPressed: () => c.deleteQuickIdea(idea.id),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------- 10. GLOBAL SEARCH ----------------

class GlobalSearchScreen extends StatefulWidget {
  const GlobalSearchScreen({required this.controller, super.key});
  final StudyController controller;

  @override
  State<GlobalSearchScreen> createState() => _GlobalSearchScreenState();
}

class _GlobalSearchScreenState extends State<GlobalSearchScreen> {
  String _query = '';
  String _filter = 'ALL';

  static const _filters = [
    'ALL',
    'Tugas',
    'Catatan',
    'Flashcard',
    'Snippet',
    'Target',
    'Ide Cepat',
    'Countdown',
    'Habit',
    'Mata Kuliah',
  ];

  @override
  Widget build(BuildContext context) {
    final results = widget.controller.searchAll(_query, filter: _filter);
    return Scaffold(
      appBar: AppBar(title: const Text('Global Search')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 6, 18, 10),
            child: Column(
              children: [
                TextField(
                  autofocus: true,
                  onChanged: (v) => setState(() => _query = v),
                  decoration: InputDecoration(
                    hintText: 'Cari tugas, catatan, flashcard, snippet...',
                    prefixIcon: const Icon(Icons.search_rounded),
                    fillColor: Theme.of(context).cardColor,
                  ),
                ),
                const SizedBox(height: 10),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: _filters.map((f) {
                      return Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          label: Text(f == 'ALL' ? 'Semua' : f,
                              style: const TextStyle(fontSize: 10.5)),
                          selected: _filter == f,
                          onSelected: (_) => setState(() => _filter = f),
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: results.isEmpty
                ? const EmptyStateView(
                    icon: Icons.search_off_rounded,
                    title: 'Tidak ditemukan',
                    subtitle: 'Coba kata kunci atau filter lain.',
                    color: AppColors.sky,
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(18, 0, 18, 28),
                    itemCount: results.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (context, i) {
                      final r = results[i];
                      return AppCard(
                        padding: const EdgeInsets.all(13),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    r.title,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 13),
                                  ),
                                  Text(
                                    r.subtitle,
                                    style: const TextStyle(
                                        color: AppColors.muted, fontSize: 11),
                                  ),
                                ],
                              ),
                            ),
                            TinyTag(label: r.type, color: AppColors.indigo),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

// ---------------- 11. BACKUP & RESTORE ----------------

class _BackupPage extends StatefulWidget {
  const _BackupPage({required this.controller});
  final StudyController controller;

  @override
  State<_BackupPage> createState() => _BackupPageState();
}

class _BackupPageState extends State<_BackupPage> {
  final _restoreCtrl = TextEditingController();
  bool _includeKey = false;
  String _status = '';

  @override
  void dispose() {
    _restoreCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final kb = (c.estimatedStorageBytes / 1024).toStringAsFixed(1);
    return Scaffold(
      appBar: AppBar(title: const Text('Backup & Restore JSON')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 6, 18, 28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AppCard(
              padding: const EdgeInsets.all(15),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Pemakaian penyimpanan lokal: $kb KB',
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: _includeKey,
                    onChanged: (v) => setState(() => _includeKey = v ?? false),
                    title: const Text(
                      'Sertakan API Key (opsional)',
                      style: TextStyle(fontSize: 12.5),
                    ),
                  ),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: () {
                        final json =
                            c.exportBackupJson(includeApiKey: _includeKey);
                        Clipboard.setData(ClipboardData(text: json));
                        setState(() {
                          _restoreCtrl.text = json;
                          _status =
                              'Backup JSON berhasil disalin ke clipboard (${(json.length / 1024).toStringAsFixed(1)} KB).';
                        });
                      },
                      icon: const Icon(Icons.download_rounded, size: 17),
                      label: const Text('Ekspor & Salin Backup JSON'),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.indigo,
                        foregroundColor: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            AppCard(
              padding: const EdgeInsets.all(15),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Pulihkan dari JSON',
                      style: TextStyle(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _restoreCtrl,
                    minLines: 5,
                    maxLines: 10,
                    style:
                        const TextStyle(fontFamily: 'monospace', fontSize: 11),
                    decoration: const InputDecoration(
                      hintText: 'Tempel JSON backup StudyCode di sini...',
                    ),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.tonalIcon(
                      onPressed: () async {
                        try {
                          await c.importBackupJson(_restoreCtrl.text);
                          setState(() => _status =
                              'Backup berhasil dipulihkan! Semua data telah diperbarui.');
                        } catch (e) {
                          setState(() => _status = 'Gagal memulihkan: $e');
                        }
                      },
                      icon: const Icon(Icons.upload_rounded, size: 17),
                      label: const Text('Pulihkan Data Sekarang'),
                    ),
                  ),
                  if (_status.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Text(_status,
                        style: const TextStyle(
                            color: AppColors.mint, fontSize: 11.5)),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

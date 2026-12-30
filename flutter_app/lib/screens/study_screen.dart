import 'package:material_ui/material_ui.dart';

import '../models/extra_models.dart';
import '../models/study_models.dart';
import '../state/study_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';
import '../widgets/motion.dart';
import 'social_screen.dart';

class StudyScreen extends StatefulWidget {
  const StudyScreen({required this.controller, super.key});

  final StudyController controller;

  @override
  State<StudyScreen> createState() => _StudyScreenState();
}

class _StudyScreenState extends State<StudyScreen> {
  int _section = 0; // 0 = Pomodoro, 1 = Flashcards, 2 = Asisten AI
  int _cardIndex = 0;
  bool _showAnswer = false;
  bool _onlyDue = false;

  // AI Study Assistant state
  final _topicCtrl = TextEditingController();
  final _materialCtrl = TextEditingController();
  String _aiOutputTitle = '';
  String _aiOutput = '';
  List<QuizQuestion> _quiz = [];

  @override
  void dispose() {
    _topicCtrl.dispose();
    _materialCtrl.dispose();
    super.dispose();
  }

  String _formatClock(int seconds) {
    final m = (seconds ~/ 60).toString().padLeft(2, '0');
    final s = (seconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  Future<void> _showAddFlashcardSheet() async {
    final topicCtrl = TextEditingController();
    final frontCtrl = TextEditingController();
    final backCtrl = TextEditingController();
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        final dark = Theme.of(context).brightness == Brightness.dark;
        return Padding(
          padding: EdgeInsets.only(
              bottom: MediaQuery.viewInsetsOf(context).bottom),
          child: Container(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 22),
            decoration: BoxDecoration(
              color: dark ? AppColors.surface : Colors.white,
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(24)),
            ),
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Tambah Flashcard',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: topicCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Topik',
                      hintText: 'mis. Algoritma, Dart, SQL',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: frontCtrl,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Pertanyaan (Depan)',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: backCtrl,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Jawaban (Belakang)',
                    ),
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: () {
                        if (frontCtrl.text.trim().isEmpty ||
                            backCtrl.text.trim().isEmpty) {
                          return;
                        }
                        Navigator.of(context).pop(true);
                      },
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.indigo,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 13),
                      ),
                      child: const Text('Simpan Kartu'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );

    if (saved == true) {
      await widget.controller.addFlashcard(
        topic: topicCtrl.text,
        front: frontCtrl.text,
        back: backCtrl.text,
      );
      setState(() {
        _cardIndex = 0;
        _showAnswer = false;
      });
    }
    topicCtrl.dispose();
    frontCtrl.dispose();
    backCtrl.dispose();
  }

  Future<void> _runAiStudy(String action, String label) async {
    if (_materialCtrl.text.trim().isEmpty && _topicCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Isi topik atau tempel materi terlebih dahulu.')),
      );
      return;
    }
    try {
      final result = await widget.controller.aiStudyAction(
        action: action,
        topic: _topicCtrl.text.trim(),
        material: _materialCtrl.text.trim(),
      );
      if (!mounted) return;
      setState(() {
        _quiz = [];
        _aiOutputTitle = label;
        _aiOutput = result;
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Future<void> _generateQuiz() async {
    if (_materialCtrl.text.trim().isEmpty && _topicCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Isi topik atau tempel materi terlebih dahulu.')),
      );
      return;
    }
    try {
      final qs = await widget.controller.aiGenerateQuiz(
        topic: _topicCtrl.text.trim(),
        material: _materialCtrl.text.trim(),
      );
      if (!mounted) return;
      setState(() {
        _aiOutput = '';
        _quiz = qs;
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Future<void> _generateCards() async {
    if (_materialCtrl.text.trim().isEmpty && _topicCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Isi topik atau tempel materi terlebih dahulu.')),
      );
      return;
    }
    try {
      final added = await widget.controller.aiGenerateFlashcards(
        topic: _topicCtrl.text.trim(),
        material: _materialCtrl.text.trim(),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$added flashcard baru ditambahkan ke deck!')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    return SingleChildScrollView(
      physics: kAppScrollPhysics,
      key: const PageStorageKey('study'),
      padding: const EdgeInsets.fromLTRB(18, 6, 18, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Ruang Belajar',
            style: Theme.of(context)
                .textTheme
                .titleLarge
                ?.copyWith(fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 3),
          Text(
            '${c.todayFocusMinutes} mnt fokus hari ini • ${c.dueFlashcardsCount} kartu perlu review',
            style: const TextStyle(color: AppColors.muted, fontSize: 11),
          ),
          const SizedBox(height: 14),
          SegmentedButton<int>(
            segments: const [
              ButtonSegment(
                value: 0,
                icon: Icon(Icons.timer_rounded, size: 16),
                label: Text('Pomodoro', style: TextStyle(fontSize: 11)),
              ),
              ButtonSegment(
                value: 1,
                icon: Icon(Icons.style_rounded, size: 16),
                label: Text('Flashcard', style: TextStyle(fontSize: 11)),
              ),
              ButtonSegment(
                value: 2,
                icon: Icon(Icons.auto_awesome_rounded, size: 16),
                label: Text('Asisten AI', style: TextStyle(fontSize: 11)),
              ),
            ],
            selected: {_section},
            onSelectionChanged: (v) => setState(() => _section = v.first),
          ),
          const SizedBox(height: 16),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 240),
            switchInCurve: kSmoothCurve,
            switchOutCurve: kSmoothCurve,
            transitionBuilder: (child, anim) => FadeTransition(
              opacity: anim,
              child: SlideTransition(
                position: Tween<Offset>(
                  begin: const Offset(0, 0.04),
                  end: Offset.zero,
                ).animate(anim),
                child: child,
              ),
            ),
            child: KeyedSubtree(
              key: ValueKey(_section),
              child: _section == 0
                  ? _buildPomodoro(c)
                  : _section == 1
                      ? _buildFlashcards(c)
                      : _buildAiAssistant(c),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPomodoro(StudyController c) {
    final totalSecs = c.modeDurationSeconds(c.timerMode);
    final progress = (c.focusSeconds / totalSecs).clamp(0.0, 1.0);
    return AppCard(
      padding: const EdgeInsets.fromLTRB(18, 20, 18, 18),
      child: Column(
        children: [
          if (c.focusTaskTitle != null && c.focusTaskTitle!.isNotEmpty) ...[
            TinyTag(
              label: 'Fokus: ${c.focusTaskTitle}',
              color: AppColors.mint,
              icon: Icons.track_changes_rounded,
            ),
            const SizedBox(height: 12),
          ],
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: ['Fokus', 'Istirahat', 'Panjang'].map((mode) {
              final active = c.timerMode == mode;
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: ChoiceChip(
                  label: Text(mode, style: const TextStyle(fontSize: 10.5)),
                  selected: active,
                  selectedColor: AppColors.indigo,
                  labelStyle: TextStyle(
                    color: active ? Colors.white : AppColors.muted,
                    fontWeight: FontWeight.w700,
                  ),
                  onSelected: (_) => c.setTimerMode(mode),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 22),
          SizedBox(
            width: 196,
            height: 196,
            child: Stack(
              alignment: Alignment.center,
              children: [
                PulseGlow(
                  active: c.timerRunning,
                  minScale: 0.93,
                  maxScale: 1.09,
                  minOpacity: 0.35,
                  duration: const Duration(milliseconds: 1400),
                  child: Container(
                    width: 172,
                    height: 172,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: AppColors.indigo
                          .withValues(alpha: c.timerRunning ? 0.11 : 0.0),
                    ),
                  ),
                ),
                SizedBox(
                  width: 184,
                  height: 184,
                  child: CircularProgressIndicator(
                    value: progress,
                    strokeWidth: 7.5,
                    strokeCap: StrokeCap.round,
                    backgroundColor: AppColors.indigo.withValues(alpha: 0.14),
                    valueColor: const AlwaysStoppedAnimation(AppColors.indigo),
                  ),
                ),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      c.timerMode.toUpperCase(),
                      style: const TextStyle(
                        color: AppColors.muted,
                        fontSize: 9.5,
                        letterSpacing: 1.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _formatClock(c.focusSeconds),
                      style: const TextStyle(
                        fontSize: 42,
                        fontWeight: FontWeight.w900,
                        letterSpacing: -1.5,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      c.timerRunning ? 'Sedang berjalan' : 'Siap mulai',
                      style:
                          const TextStyle(color: AppColors.muted, fontSize: 10),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              MagneticButton(
                borderRadius: 24,
                child: FilledButton.icon(
                  onPressed: () => c.toggleTimer(
                    onFinished: () {
                      if (!mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Sesi selesai! Kerja bagus!'),
                        ),
                      );
                    },
                  ),
                  icon: Icon(
                    c.timerRunning
                        ? Icons.pause_rounded
                        : Icons.play_arrow_rounded,
                  ),
                  label: Text(c.timerRunning ? 'Jeda' : 'Mulai Fokus'),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.indigo,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 22, vertical: 12),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              IconButton.filledTonal(
                onPressed: c.resetTimer,
                tooltip: 'Reset timer',
                icon: const Icon(Icons.refresh_rounded),
              ),
            ],
          ),
          const SizedBox(height: 16),
          TinyTag(
            label:
                '${c.todayFocusSessions} sesi hari ini • ${c.todayFocusMinutes} mnt',
            color: AppColors.indigo,
            icon: Icons.auto_awesome_rounded,
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () {
              final taskPart = (c.focusTaskTitle != null &&
                      c.focusTaskTitle!.trim().isNotEmpty)
                  ? '\nFokus saat ini: ${c.focusTaskTitle!.trim()}'
                  : '';
              final summary =
                  'Progres Belajar Hari Ini\n'
                  '• Sesi Pomodoro: ${c.todayFocusSessions} sesi (${c.todayFocusMinutes} menit)\n'
                  '• Streak Belajar: ${c.studyStreakDays} hari berturut-turut'
                  '$taskPart';
              showShareToSocialSheet(
                context,
                c,
                title: 'Bagikan Progres ke Teman',
                content: summary,
                messageType: 'progress',
              );
            },
            icon: const Icon(Icons.share_rounded, size: 16),
            label: const Text(
              'Bagikan Progres ke Teman',
              style: TextStyle(fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFlashcards(StudyController c) {
    final cards = _onlyDue
        ? c.flashcards.where((e) => e.isDueToday).toList()
        : c.flashcards;
    final safeIndex = cards.isEmpty ? 0 : _cardIndex % cards.length;
    final activeCard = cards.isEmpty ? null : cards[safeIndex];

    return Column(
      children: [
        Row(
          children: [
            FilterChip(
              label: Text(
                'Perlu Review (${c.dueFlashcardsCount})',
                style: const TextStyle(fontSize: 10.5),
              ),
              selected: _onlyDue,
              onSelected: (v) => setState(() {
                _onlyDue = v;
                _cardIndex = 0;
                _showAnswer = false;
              }),
            ),
            const Spacer(),
            if (c.flashcards.isNotEmpty)
              IconButton(
                tooltip: 'Hapus semua kartu',
                onPressed: c.clearAllFlashcards,
                icon: const Icon(Icons.delete_sweep_outlined,
                    size: 19, color: AppColors.muted),
              ),
            FilledButton.icon(
              onPressed: _showAddFlashcardSheet,
              icon: const Icon(Icons.add_rounded, size: 17),
              label: const Text('Kartu'),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.indigo,
                foregroundColor: Colors.white,
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (activeCard == null)
          EmptyStateView(
            icon: Icons.style_outlined,
            title: _onlyDue
                ? 'Tidak ada kartu jatuh tempo!'
                : 'Belum ada flashcard',
            subtitle: 'Tambahkan kartu baru atau buat lewat tab Asisten AI.',
          )
        else ...[
          _FlashcardView(
            card: activeCard,
            indexLabel: '${safeIndex + 1}/${cards.length}',
            showAnswer: _showAnswer,
            onFlip: () => setState(() => _showAnswer = !_showAnswer),
            onDelete: () async {
              await c.deleteFlashcard(activeCard.id);
              setState(() {
                _showAnswer = false;
                _cardIndex = 0;
              });
            },
          ),
          const SizedBox(height: 12),
          if (_showAnswer) ...[
            const Text(
              'Seberapa mudah kamu mengingatnya?',
              style: TextStyle(color: AppColors.muted, fontSize: 10.5),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                _RateButton(
                  label: 'Lagi',
                  color: AppColors.rose,
                  onTap: () => _rate(activeCard, 1),
                ),
                const SizedBox(width: 6),
                _RateButton(
                  label: 'Sulit',
                  color: AppColors.amber,
                  onTap: () => _rate(activeCard, 2),
                ),
                const SizedBox(width: 6),
                _RateButton(
                  label: 'Baik',
                  color: AppColors.sky,
                  onTap: () => _rate(activeCard, 3),
                ),
                const SizedBox(width: 6),
                _RateButton(
                  label: 'Mudah',
                  color: AppColors.mint,
                  onTap: () => _rate(activeCard, 4),
                ),
              ],
            ),
          ] else
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                TextButton.icon(
                  onPressed: () => setState(() {
                    _cardIndex = (safeIndex - 1 + cards.length) % cards.length;
                    _showAnswer = false;
                  }),
                  icon: const Icon(Icons.chevron_left_rounded),
                  label: const Text('Sebelumnya'),
                ),
                TextButton.icon(
                  onPressed: () => setState(() {
                    _cardIndex = (safeIndex + 1) % cards.length;
                    _showAnswer = false;
                  }),
                  icon: const Icon(Icons.chevron_right_rounded),
                  label: const Text('Berikutnya'),
                ),
              ],
            ),
        ],
      ],
    );
  }

  Widget _buildAiAssistant(StudyController c) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppCard(
          padding: const EdgeInsets.all(15),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: _topicCtrl,
                decoration: const InputDecoration(
                  labelText: 'Topik / Mata Kuliah',
                  hintText: 'Mis. Algoritma Sorting / Rekayasa Perangkat Lunak',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _materialCtrl,
                minLines: 4,
                maxLines: 8,
                decoration: const InputDecoration(
                  labelText: 'Tempel Materi Belajar',
                  hintText: 'Tulis atau tempel teks materi di sini...',
                  alignLabelWithHint: true,
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.icon(
                    onPressed: c.studyBusy
                        ? null
                        : () => _runAiStudy('summarize', 'Ringkasan Materi'),
                    icon: const Icon(Icons.summarize_outlined, size: 16),
                    label: const Text('Ringkas'),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.indigo,
                      foregroundColor: Colors.white,
                    ),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: c.studyBusy
                        ? null
                        : () => _runAiStudy('analogy', 'Analogi Sederhana'),
                    icon: const Icon(Icons.lightbulb_outline_rounded, size: 16),
                    label: const Text('Analogi'),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: c.studyBusy ? null : _generateQuiz,
                    icon: const Icon(Icons.quiz_outlined, size: 16),
                    label: const Text('Buat Kuis'),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: c.studyBusy ? null : _generateCards,
                    icon: const Icon(Icons.style_outlined, size: 16),
                    label: const Text('+ Flashcard'),
                  ),
                  OutlinedButton.icon(
                    onPressed: c.studyBusy
                        ? null
                        : () => _runAiStudy('video', 'Rekomendasi Video'),
                    icon: const Icon(Icons.ondemand_video_rounded, size: 16),
                    label: const Text('Video'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () async {
                      if (_topicCtrl.text.trim().isEmpty &&
                          _materialCtrl.text.trim().isEmpty) {
                        return;
                      }
                      await c.saveStudyPack(
                        title: _topicCtrl.text.trim().isEmpty
                            ? 'Paket Belajar'
                            : _topicCtrl.text.trim(),
                        topic: _topicCtrl.text.trim(),
                        material: _materialCtrl.text.trim(),
                      );
                      if (!mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Paket belajar disimpan!')),
                      );
                    },
                    icon: const Icon(Icons.bookmark_add_outlined, size: 16),
                    label: const Text('Simpan Paket'),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (c.extra.studyPacks.isNotEmpty) ...[
          const SizedBox(height: 12),
          const Text(
            'PAKET BELAJAR TERSIMPAN',
            style: TextStyle(
              color: AppColors.muted,
              fontSize: 10,
              letterSpacing: 1.1,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: c.extra.studyPacks.map((pack) {
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: InputChip(
                    label: Text(pack.title,
                        style: const TextStyle(fontSize: 11)),
                    onPressed: () {
                      setState(() {
                        _topicCtrl.text = pack.topic;
                        _materialCtrl.text = pack.material;
                      });
                    },
                    onDeleted: () => c.deleteStudyPack(pack.id),
                  ),
                );
              }).toList(),
            ),
          ),
        ],
        if (c.studyBusy) ...[
          const SizedBox(height: 12),
          const AppCard(
            padding: EdgeInsets.all(16),
            child: Row(
              children: [
                SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                SizedBox(width: 12),
                Text('Asisten AI sedang memproses materi...'),
              ],
            ),
          ),
        ],
        if (_aiOutput.isNotEmpty) ...[
          const SizedBox(height: 12),
          AppCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        _aiOutputTitle,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          color: AppColors.indigo,
                        ),
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () async {
                        await c.addNote(
                          title: _topicCtrl.text.trim().isEmpty
                              ? _aiOutputTitle
                              : '${_topicCtrl.text.trim()} — $_aiOutputTitle',
                          category: 'Belajar',
                          body: _aiOutput,
                        );
                        if (!mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                              content: Text('Disimpan ke Catatan Belajar!')),
                        );
                      },
                      icon: const Icon(Icons.note_add_outlined, size: 15),
                      label: const Text('Ke Catatan',
                          style: TextStyle(fontSize: 11)),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                MarkdownLiteText(text: _aiOutput, fontSize: 14),
              ],
            ),
          ),
        ],
        if (_quiz.isNotEmpty) ...[
          const SizedBox(height: 12),
          ..._quiz.asMap().entries.map((entry) {
            final idx = entry.key;
            final q = entry.value;
            final answered = q.selectedIndex != null;
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: AppCard(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${idx + 1}. ${q.question}',
                      style: const TextStyle(
                          fontWeight: FontWeight.w700, fontSize: 13.5),
                    ),
                    const SizedBox(height: 8),
                    ...q.options.asMap().entries.map((opt) {
                      final isSelected = q.selectedIndex == opt.key;
                      final isCorrect = opt.key == q.answerIndex;
                      Color? border;
                      if (answered && isCorrect) border = AppColors.mint;
                      if (answered && isSelected && !isCorrect) {
                        border = AppColors.rose;
                      }
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: InkWell(
                          onTap: () =>
                              setState(() => q.selectedIndex = opt.key),
                          borderRadius: BorderRadius.circular(10),
                          child: Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 9),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: border ??
                                    AppColors.line.withValues(alpha: 0.7),
                              ),
                              color: isSelected
                                  ? AppColors.indigo.withValues(alpha: 0.14)
                                  : null,
                            ),
                            child: Text(
                              opt.value,
                              style: const TextStyle(fontSize: 12.5),
                            ),
                          ),
                        ),
                      );
                    }),
                    if (answered && q.explanation.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        q.explanation,
                        style: const TextStyle(
                            color: AppColors.mint, fontSize: 11.5),
                      ),
                    ],
                  ],
                ),
              ),
            );
          }),
        ],
      ],
    );
  }

  Future<void> _rate(Flashcard card, int rating) async {
    await widget.controller.reviewFlashcard(card, rating);
    if (!mounted) return;
    setState(() {
      _showAnswer = false;
      _cardIndex += 1;
    });
  }
}

class _FlashcardView extends StatelessWidget {
  const _FlashcardView({
    required this.card,
    required this.indexLabel,
    required this.showAnswer,
    required this.onFlip,
    required this.onDelete,
  });

  final Flashcard card;
  final String indexLabel;
  final bool showAnswer;
  final VoidCallback onFlip;
  final VoidCallback onDelete;

  Widget _buildFace({required bool isAnswer}) {
    final accent = isAnswer ? AppColors.mint : AppColors.indigo;
    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(minHeight: 190),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: LinearGradient(
          colors: isAnswer
              ? const [Color(0xFF17493F), Color(0xFF183B39)]
              : const [Color(0xFF24264F), Color(0xFF1E2B4A)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        border: Border.all(color: accent.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              TinyTag(
                label: isAnswer ? 'JAWABAN' : 'PERTANYAAN',
                color: accent,
              ),
              const SizedBox(width: 6),
              TinyTag(label: card.topic, color: AppColors.sky),
              const Spacer(),
              Text(
                indexLabel,
                style: const TextStyle(color: AppColors.muted, fontSize: 10),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                onPressed: onDelete,
                icon: const Icon(Icons.delete_outline_rounded,
                    size: 17, color: AppColors.muted),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Text(
            isAnswer ? card.back : card.front,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 15,
              height: 1.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 20),
          Text(
            isAnswer
                ? 'Pilih tingkat pengingat di bawah • Review berikutnya: ${card.nextReview}'
                : 'Ketuk kartu untuk melihat jawaban',
            style: const TextStyle(color: Color(0xFFAAB7CE), fontSize: 10),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onFlip,
      child: FlipCard3D(
        showBack: showAnswer,
        front: _buildFace(isAnswer: false),
        back: _buildFace(isAnswer: true),
      ),
    );
  }
}

class _RateButton extends StatelessWidget {
  const _RateButton({
    required this.label,
    required this.color,
    required this.onTap,
  });

  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Material(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 11),
            child: Center(
              child: Text(
                label,
                style: TextStyle(
                  color: color,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

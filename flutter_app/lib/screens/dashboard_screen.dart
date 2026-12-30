import 'package:material_ui/material_ui.dart';

import '../models/study_models.dart';
import '../state/study_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';
import '../widgets/motion.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({
    required this.controller,
    required this.onSelectTab,
    required this.onOpenAddTask,
    required this.onOpenCodingLab,
    required this.onOpenNotes,
    required this.onOpenTools,
    required this.onOpenSearch,
    this.onOpenSocial,
    super.key,
  });

  final StudyController controller;
  final ValueChanged<int> onSelectTab;
  final VoidCallback onOpenAddTask;
  final VoidCallback onOpenCodingLab;
  final VoidCallback onOpenNotes;
  final VoidCallback onOpenTools;
  final VoidCallback onOpenSearch;
  final VoidCallback? onOpenSocial;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  final _scrollController = ScrollController();

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final onSelectTab = widget.onSelectTab;
    final onOpenAddTask = widget.onOpenAddTask;
    final onOpenCodingLab = widget.onOpenCodingLab;
    final onOpenNotes = widget.onOpenNotes;
    final onOpenTools = widget.onOpenTools;
    final onOpenSearch = widget.onOpenSearch;
    final pendingTasks =
        controller.tasks.where((t) => !t.done).take(4).toList();
    final weekly = controller.weeklyActivity;
    final maxScore = weekly.fold<int>(1, (acc, e) => e.$2 > acc ? e.$2 : acc);
    final totalWeekTodos = weekly.fold<int>(0, (acc, e) => acc + e.$3);
    final totalWeekMins = weekly.fold<int>(0, (acc, e) => acc + e.$4);

    return Stack(
      children: [
        SingleChildScrollView(
          controller: _scrollController,
          physics: kAppScrollPhysics,
          key: const PageStorageKey('dashboard'),
          padding: const EdgeInsets.fromLTRB(18, 6, 18, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SoftEntrance(
                child: TiltCard(
                  borderRadius: 25,
                  maxTilt: 0.045,
                  glowColor: Colors.white,
                  glowOpacity: 0.14,
                  child: _HeroBanner(
                    dateText: formatIndoDateShort(DateTime.now()),
                    pendingCount: controller.pendingTasksCount,
                    streakDays: controller.studyStreakDays,
                    todaySessions: controller.todayFocusSessions,
                    onAddTask: onOpenAddTask,
                    onStartFocus: () => onSelectTab(2),
                    onOpenSearch: onOpenSearch,
                  ),
                ),
              ),
              if (controller.nearestCountdown != null) ...[
                const SizedBox(height: 12),
                ScrollReveal(
                  child: AppCard(
                    onTap: onOpenTools,
                    borderColor: AppColors.rose.withValues(alpha: 0.4),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 11),
                    child: Row(
                      children: [
                        const Icon(Icons.hourglass_bottom_rounded,
                            color: AppColors.rose, size: 19),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            controller.nearestCountdown!.title,
                            style: const TextStyle(
                                fontSize: 12, fontWeight: FontWeight.w800),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        TinyTag(
                          label: controller.nearestCountdown!.daysRemaining == 0
                              ? 'Hari ini!'
                              : 'H-${controller.nearestCountdown!.daysRemaining}',
                          color: AppColors.rose,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 16),
              ScrollReveal(
                child: Row(
                  children: [
                    Expanded(
                      child: _StatTile(
                        label: 'Tugas Aktif',
                        value: '${controller.pendingTasksCount}',
                        detail: '${controller.completedTasksCount} selesai',
                        icon: Icons.check_box_rounded,
                        color: AppColors.mint,
                        onTap: () => onSelectTab(1),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _StatTile(
                        label: 'Fokus Hari Ini',
                        value: '${controller.todayFocusSessions}',
                        detail: 'Streak: ${controller.studyStreakDays} hari',
                        icon: Icons.timer_rounded,
                        color: AppColors.amber,
                        onTap: () => onSelectTab(2),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              ScrollReveal(
                child: Row(
                  children: [
                    Expanded(
                      child: _StatTile(
                        label: 'Catatan',
                        value: '${controller.notes.length}',
                        detail: '${controller.snippets.length} snippet kode',
                        icon: Icons.sticky_note_2_rounded,
                        color: AppColors.sky,
                        onTap: onOpenNotes,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _StatTile(
                        label: 'Flashcard',
                        value: '${controller.flashcards.length}',
                        detail: '${controller.dueFlashcardsCount} perlu review',
                        icon: Icons.style_rounded,
                        color: AppColors.indigo,
                        onTap: () => onSelectTab(2),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 22),
              SectionHeading(
                title: 'Progres Mingguan (7 Hari Terakhir)',
                trailing: 'Fokus',
                onTap: () => onSelectTab(2),
              ),
              const SizedBox(height: 10),
              ScrollReveal(
                child: AppCard(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.bar_chart_rounded,
                              size: 17, color: AppColors.indigo),
                          const SizedBox(width: 7),
                          Expanded(
                            child: Text(
                              '$totalWeekTodos tugas selesai • $totalWeekMins mnt fokus',
                              style: const TextStyle(
                                  color: AppColors.muted, fontSize: 10.5),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: AppColors.amber.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.local_fire_department_rounded,
                                    size: 12, color: AppColors.amber),
                                const SizedBox(width: 3),
                                Text(
                                  '${controller.studyStreakDays} hari',
                                  style: const TextStyle(
                                    color: AppColors.amber,
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      SizedBox(
                        height: 78,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: List.generate(weekly.length, (i) {
                            final entry = weekly[i];
                            final isToday = i == weekly.length - 1;
                            final ratio = entry.$2 == 0
                                ? 0.08
                                : (entry.$2 / maxScore).clamp(0.16, 1.0);
                            return Expanded(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.end,
                                children: [
                                  if (entry.$3 > 0 || entry.$4 > 0)
                                    Padding(
                                      padding: const EdgeInsets.only(bottom: 3),
                                      child: Text(
                                        entry.$3 > 0
                                            ? '${entry.$3}✓'
                                            : '${entry.$4}m',
                                        style: TextStyle(
                                          fontSize: 8.5,
                                          color: isToday
                                              ? AppColors.indigo
                                              : AppColors.muted,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  Expanded(
                                    child: Align(
                                      alignment: Alignment.bottomCenter,
                                      child: TweenAnimationBuilder<double>(
                                        tween: Tween(begin: 0.08, end: ratio),
                                        duration: Duration(
                                            milliseconds: 380 + i * 55),
                                        curve: Curves.easeOutCubic,
                                        builder: (context, value, child) =>
                                            FractionallySizedBox(
                                          heightFactor: value,
                                          child: child,
                                        ),
                                        child: Container(
                                          width: 16,
                                          decoration: BoxDecoration(
                                            borderRadius:
                                                BorderRadius.circular(7),
                                            gradient: LinearGradient(
                                              colors: isToday
                                                  ? [
                                                      AppColors.indigo,
                                                      AppColors.violet
                                                    ]
                                                  : [
                                                      AppColors.indigo
                                                          .withValues(
                                                              alpha:
                                                                  entry.$2 > 0
                                                                      ? 0.55
                                                                      : 0.16),
                                                      AppColors.indigo
                                                          .withValues(
                                                              alpha:
                                                                  entry.$2 > 0
                                                                      ? 0.25
                                                                      : 0.08),
                                                    ],
                                              begin: Alignment.topCenter,
                                              end: Alignment.bottomCenter,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    entry.$1,
                                    style: TextStyle(
                                      fontSize: 9.5,
                                      color: isToday
                                          ? AppColors.indigo
                                          : AppColors.muted,
                                      fontWeight: isToday
                                          ? FontWeight.w800
                                          : FontWeight.w500,
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 22),
              SectionHeading(
                title: 'Prioritas Hari Ini',
                trailing: 'Semua tugas',
                onTap: () => onSelectTab(1),
              ),
              const SizedBox(height: 10),
              if (pendingTasks.isEmpty)
                ScrollReveal(
                  child: AppCard(
                    padding: const EdgeInsets.all(18),
                    child: const Row(
                      children: [
                        Icon(Icons.verified_rounded,
                            color: AppColors.mint, size: 22),
                        SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'Semua tugas selesai! Saatnya istirahat atau tambah target baru.',
                            style: TextStyle(
                                color: AppColors.muted, fontSize: 11.5),
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              else
                ...pendingTasks.asMap().entries.map(
                      (entry) => Padding(
                        padding: const EdgeInsets.only(bottom: 9),
                        child: ScrollRevealItem(
                          index: entry.key,
                          child: _DashboardTaskRow(
                            task: entry.value,
                            onToggle: () async {
                              final spawned =
                                  await controller.toggleTask(entry.value);
                              if (spawned && context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      'Jadwal berulang (${repeatLabel(entry.value.repeat)}) berikutnya otomatis dibuat!',
                                    ),
                                  ),
                                );
                              }
                            },
                          ),
                        ),
                      ),
                    ),
              const SizedBox(height: 12),
              const SectionHeading(title: 'Ruang Belajar Interaktif'),
              const SizedBox(height: 10),
              ScrollReveal(
                child: Row(
                  children: [
                    Expanded(
                      child: _QuickSpaceCard(
                        icon: Icons.terminal_rounded,
                        title: 'Lab Coding',
                        subtitle: 'Debug & snippet',
                        color: AppColors.sky,
                        onTap: onOpenCodingLab,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _QuickSpaceCard(
                        icon: Icons.forum_rounded,
                        title: 'Chat AI Bebas',
                        subtitle: 'Asisten belajar',
                        color: AppColors.mint,
                        onTap: () => onSelectTab(3),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              ScrollReveal(
                child: Row(
                  children: [
                    Expanded(
                      child: _QuickSpaceCard(
                        icon: Icons.widgets_rounded,
                        title: 'Pusat Fitur',
                        subtitle: '11 tools lengkap',
                        color: AppColors.indigo,
                        onTap: onOpenTools,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _QuickSpaceCard(
                        icon: Icons.sticky_note_2_rounded,
                        title: 'Catatan Belajar',
                        subtitle: '${controller.notes.length} catatan',
                        color: AppColors.amber,
                        onTap: onOpenNotes,
                      ),
                    ),
                  ],
                ),
              ),
              if (widget.onOpenSocial != null) ...[
                const SizedBox(height: 10),
                ScrollReveal(
                  child: _QuickSpaceCard(
                    icon: Icons.groups_rounded,
                    title: 'Teman & Grup Belajar',
                    subtitle: controller.isSignedIn
                        ? 'Chat real-time, grup & berbagi progres'
                        : 'Masuk akun Supabase untuk belajar bareng',
                    color: AppColors.rose,
                    onTap: widget.onOpenSocial!,
                  ),
                ),
              ],
            ],
          ),
        ),
        Positioned(
          right: 18,
          bottom: 18,
          child: BackToTopButton(
            controller: _scrollController,
            threshold: 420,
            heroTag: 'dashboard-back-to-top',
          ),
        ),
      ],
    );
  }
}

class _HeroBanner extends StatelessWidget {
  const _HeroBanner({
    required this.dateText,
    required this.pendingCount,
    required this.streakDays,
    required this.todaySessions,
    required this.onAddTask,
    required this.onStartFocus,
    required this.onOpenSearch,
  });

  final String dateText;
  final int pendingCount;
  final int streakDays;
  final int todaySessions;
  final VoidCallback onAddTask;
  final VoidCallback onStartFocus;
  final VoidCallback onOpenSearch;

  @override
  Widget build(BuildContext context) {
    final summary = pendingCount == 0
        ? 'Semua tugas selesai • $streakDays hari streak • $todaySessions sesi fokus hari ini'
        : '$pendingCount tugas menunggu • $streakDays hari streak • $todaySessions sesi fokus hari ini';

    return Container(
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(25),
        gradient: const LinearGradient(
          colors: [
            Color(0xFF3438A5),
            Color(0xFF5443C9),
            Color(0xFF285595),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.indigo.withValues(alpha: 0.24),
            blurRadius: 28,
            offset: const Offset(0, 14),
          ),
        ],
      ),
      child: Stack(
        children: [
          Positioned(
            right: -30,
            top: -50,
            child: Container(
              width: 170,
              height: 170,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.07),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  dateText,
                  style: const TextStyle(
                    color: Color(0xFFD7D8FF),
                    fontSize: 10,
                    letterSpacing: 1.1,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 10),
                const Text(
                  'Belajar sedikit,\nmaju setiap hari.',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 23,
                    height: 1.15,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.6,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  summary,
                  style: const TextStyle(
                    color: Color(0xFFDADFFF),
                    fontSize: 11,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _PillButton(
                      icon: Icons.add_rounded,
                      label: 'Tambah tugas',
                      filled: true,
                      onTap: onAddTask,
                    ),
                    _PillButton(
                      icon: Icons.timer_outlined,
                      label: 'Mulai fokus',
                      onTap: onStartFocus,
                    ),
                    _PillButton(
                      icon: Icons.search_rounded,
                      label: 'Cari cepat',
                      onTap: onOpenSearch,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PillButton extends StatelessWidget {
  const _PillButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.filled = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    return MagneticButton(
      strength: 3.5,
      pressedScale: 0.95,
      glowColor: filled ? Colors.white : AppColors.indigo,
      borderRadius: 13,
      child: Material(
        color: filled ? Colors.white : Colors.white.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(13),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(13),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  icon,
                  size: 15,
                  color: filled ? const Color(0xFF39388F) : Colors.white,
                ),
                const SizedBox(width: 5),
                Text(
                  label,
                  style: TextStyle(
                    color: filled ? const Color(0xFF39388F) : Colors.white,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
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

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.label,
    required this.value,
    required this.detail,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  final String label;
  final String value;
  final String detail;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(color: AppColors.muted, fontSize: 11),
                ),
              ),
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(icon, size: 16, color: color),
              ),
            ],
          ),
          const SizedBox(height: 10),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            transitionBuilder: (child, anim) =>
                ScaleTransition(scale: anim, child: child),
            child: Text(
              value,
              key: ValueKey(value),
              style: const TextStyle(
                fontWeight: FontWeight.w900,
                fontSize: 25,
                height: 1,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            detail,
            style: TextStyle(
                color: color, fontSize: 10, fontWeight: FontWeight.w600),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

class _DashboardTaskRow extends StatelessWidget {
  const _DashboardTaskRow({required this.task, required this.onToggle});

  final StudyTask task;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final priorityColor = switch (task.priority) {
      'Tinggi' => AppColors.rose,
      'Rendah' => AppColors.mint,
      _ => AppColors.amber,
    };

    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
      child: Row(
        children: [
          InkWell(
            onTap: onToggle,
            customBorder: const CircleBorder(),
            child: Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: task.done ? AppColors.mint : Colors.transparent,
                border: Border.all(
                  color: task.done ? AppColors.mint : const Color(0xFF68768C),
                  width: 1.5,
                ),
              ),
              child: task.done
                  ? const Icon(Icons.check_rounded,
                      size: 14, color: Color(0xFF10241D))
                  : null,
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  task.title,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 5),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    TinyTag(label: task.category, color: AppColors.indigo),
                    TinyTag(label: task.priority, color: priorityColor),
                    if (task.isRecurring)
                      TinyTag(
                        label: repeatLabel(task.repeat),
                        color: AppColors.mint,
                        icon: Icons.repeat_rounded,
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickSpaceCard extends StatelessWidget {
  const _QuickSpaceCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(icon, size: 19, color: color),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                      fontSize: 11.5, fontWeight: FontWeight.w800),
                ),
                Text(
                  subtitle,
                  style: const TextStyle(color: AppColors.muted, fontSize: 9.5),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

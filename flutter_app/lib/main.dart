import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'screens/chat_screen.dart';
import 'screens/coding_lab_screen.dart';
import 'screens/dashboard_screen.dart';
import 'screens/menu_screen.dart';
import 'screens/notes_screen.dart';
import 'screens/social_screen.dart';
import 'screens/study_screen.dart';
import 'screens/todo_screen.dart';
import 'screens/tools_screen.dart';
import 'services/local_storage.dart';
import 'services/notification_service.dart';
import 'state/study_controller.dart';
import 'theme/app_theme.dart';
import 'widgets/common_widgets.dart';
import 'widgets/motion.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final storage = await LocalStorageService.create();
  final controller = StudyController(storage: storage)..loadInitialData();
  await NotificationService.instance.initialize();
  unawaited(NotificationService.instance.syncTaskReminders(controller.tasks));
  runApp(StudyCodeApp(controller: controller));
}

class StudyCodeApp extends StatelessWidget {
  const StudyCodeApp({required this.controller, super.key});

  final StudyController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        return MaterialApp(
          debugShowCheckedModeBanner: false,
          title: 'StudyCode AI',
          theme: buildAppTheme(lightMode: controller.lightMode),
          home: StudyShell(controller: controller),
        );
      },
    );
  }
}

class StudyShell extends StatefulWidget {
  const StudyShell({required this.controller, super.key});

  final StudyController controller;

  @override
  State<StudyShell> createState() => _StudyShellState();
}

class _BannerData {
  _BannerData({
    required this.title,
    required this.body,
    required this.payload,
  });

  final String title;
  final String body;
  final String payload;
}

class _StudyShellState extends State<StudyShell> with WidgetsBindingObserver {
  int _selectedTab = 0;
  _BannerData? _banner;
  Timer? _bannerTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.controller.onInAppNotification = _showInAppBanner;
    unawaited(
      NotificationService.instance.initialize(onTap: _handleNotificationTap),
    );
    if (widget.controller.isSignedIn) {
      unawaited(_ensureSession());
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && widget.controller.isSignedIn) {
      unawaited(_ensureSession());
    }
  }

  Future<void> _ensureSession() async {
    final session = await widget.controller.ensureFreshSession();
    if (session == null && widget.controller.isSignedIn) {
      await widget.controller.handleSessionExpired();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _bannerTimer?.cancel();
    if (widget.controller.onInAppNotification == _showInAppBanner) {
      widget.controller.onInAppNotification = null;
    }
    super.dispose();
  }

  void _handleNotificationTap(String? payload) {
    if (!mounted) return;
    switch (payload) {
      case 'todo':
        _selectTab(1);
        break;
      case 'study':
        _selectTab(2);
        break;
      case 'chat':
        _selectTab(3);
        break;
      case 'menu':
        _selectTab(4);
        break;
      case 'countdown':
        _openTools();
        break;
      default:
        _selectTab(0);
    }
  }

  void _showInAppBanner(String title, String body, String payload) {
    if (!mounted) return;
    _bannerTimer?.cancel();
    setState(() {
      _banner = _BannerData(title: title, body: body, payload: payload);
    });
    _bannerTimer = Timer(const Duration(seconds: 4), () {
      if (mounted) setState(() => _banner = null);
    });
  }

  void _dismissBanner() {
    _bannerTimer?.cancel();
    if (mounted) setState(() => _banner = null);
  }

  void _selectTab(int index) {
    setState(() => _selectedTab = index);
  }

  void _openCodingLab() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CodingLabScreen(
          controller: widget.controller,
          onOpenSettings: () => _selectTab(4),
        ),
      ),
    );
  }

  void _openNotes() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => NotesScreen(controller: widget.controller),
      ),
    );
  }

  void _openTools() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ToolsHubScreen(controller: widget.controller),
      ),
    );
  }

  void _openSearch() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => GlobalSearchScreen(controller: widget.controller),
      ),
    );
  }

  void _openSocial() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SocialScreen(
          controller: widget.controller,
          onOpenLogin: () => _selectTab(4),
        ),
      ),
    );
  }

  void _openNotifications() {
    final items = widget.controller.notifications;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        final dark = Theme.of(context).brightness == Brightness.dark;
        return Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.76,
          ),
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 22),
          decoration: BoxDecoration(
            color: dark ? AppColors.surface : Colors.white,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Notifikasi & Pengingat',
                        style: TextStyle(
                            fontSize: 17, fontWeight: FontWeight.w900),
                      ),
                    ),
                    TinyTag(
                      label: '${items.length}',
                      color: items.isEmpty ? AppColors.mint : AppColors.rose,
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.tonalIcon(
                      onPressed: () async {
                        final granted =
                            await widget.controller.enableDeviceNotifications();
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              granted
                                  ? 'Notifikasi perangkat aktif & pengingat tugas dijadwalkan.'
                                  : 'Aktifkan izin notifikasi di pengaturan aplikasi HP.',
                            ),
                          ),
                        );
                      },
                      icon: const Icon(Icons.notifications_active_outlined,
                          size: 16),
                      label: const Text(
                        'Aktifkan Izin',
                        style: TextStyle(fontSize: 11.5),
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: () async {
                        Navigator.of(context).pop();
                        await widget.controller.sendTestNotification();
                      },
                      icon: const Icon(Icons.send_to_mobile_rounded, size: 16),
                      label: const Text(
                        'Tes Notifikasi',
                        style: TextStyle(fontSize: 11.5),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (items.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 20),
                    child: EmptyStateView(
                      icon: Icons.notifications_none_rounded,
                      title: 'Semua aman!',
                      subtitle:
                          'Tidak ada tugas terlambat atau pengingat aktif.',
                    ),
                  )
                else
                  Flexible(
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: items.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (context, i) {
                        final n = items[i];
                        final color = n.urgent
                            ? AppColors.rose
                            : (n.category == 'study'
                                ? AppColors.indigo
                                : AppColors.amber);
                        return AppCard(
                          onTap: () {
                            Navigator.of(context).pop();
                            if (n.category == 'todo') _selectTab(1);
                            if (n.category == 'study') _selectTab(2);
                            if (n.category == 'countdown') _openTools();
                          },
                          padding: const EdgeInsets.all(12),
                          child: Row(
                            children: [
                              Icon(Icons.notifications_active_rounded,
                                  color: color, size: 19),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      n.title,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 12.5,
                                      ),
                                    ),
                                    Text(
                                      n.subtitle,
                                      style: const TextStyle(
                                        color: AppColors.muted,
                                        fontSize: 10.5,
                                      ),
                                    ),
                                  ],
                                ),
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
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final pages = [
      DashboardScreen(
        controller: c,
        onSelectTab: _selectTab,
        onOpenAddTask: () => openQuickAddTaskSheet(context, c),
        onOpenCodingLab: _openCodingLab,
        onOpenNotes: _openNotes,
        onOpenTools: _openTools,
        onOpenSearch: _openSearch,
        onOpenSocial: _openSocial,
      ),
      TodoScreen(
        controller: c,
        onStartFocus: () => _selectTab(2),
      ),
      StudyScreen(controller: c),
      ChatScreen(
        controller: c,
        onOpenSettings: () => _selectTab(4),
      ),
      MenuScreen(
        controller: c,
        onOpenCodingLab: _openCodingLab,
        onOpenNotes: _openNotes,
        onOpenTools: _openTools,
        onOpenSearch: _openSearch,
        onOpenSocial: _openSocial,
        onSelectTab: _selectTab,
      ),
    ];

    final syncDotColor = switch (c.syncStatus) {
      SyncStatusKind.success => AppColors.mint,
      SyncStatusKind.error => AppColors.rose,
      SyncStatusKind.busy => AppColors.amber,
      SyncStatusKind.idle => AppColors.muted,
    };

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Stack(
          children: [
            Column(
              children: [
                _HeaderBar(
                  controller: c,
                  syncDotColor: syncDotColor,
                  onOpenMenu: () => _selectTab(4),
                  onOpenNotifications: _openNotifications,
                ),
                Expanded(
                  child: IndexedStack(
                    index: _selectedTab,
                    children: List.generate(
                      pages.length,
                      (i) => AnimatedTabPane(
                        active: i == _selectedTab,
                        child: pages[i],
                      ),
                    ),
                  ),
                ),
              ],
            ),
            Positioned(
              top: 6,
              left: 14,
              right: 14,
              child: IgnorePointer(
                ignoring: _banner == null,
                child: AnimatedSlide(
                  offset: _banner != null ? Offset.zero : const Offset(0, -1.2),
                  duration: const Duration(milliseconds: 300),
                  curve: Curves.easeOutCubic,
                  child: AnimatedOpacity(
                    opacity: _banner != null ? 1 : 0,
                    duration: const Duration(milliseconds: 220),
                    child: _banner == null
                        ? const SizedBox.shrink()
                        : GestureDetector(
                            onTap: () {
                              final p = _banner!.payload;
                              _dismissBanner();
                              _handleNotificationTap(p);
                            },
                            onVerticalDragEnd: (_) => _dismissBanner(),
                            child: Container(
                              padding: const EdgeInsets.fromLTRB(14, 11, 8, 11),
                              decoration: BoxDecoration(
                                color: dark
                                    ? AppColors.surfaceRaised
                                    : Colors.white,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color:
                                      AppColors.indigo.withValues(alpha: 0.45),
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black
                                        .withValues(alpha: dark ? 0.45 : 0.12),
                                    blurRadius: 18,
                                    offset: const Offset(0, 6),
                                  ),
                                ],
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 34,
                                    height: 34,
                                    decoration: BoxDecoration(
                                      color: AppColors.indigo
                                          .withValues(alpha: 0.15),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: const Icon(
                                      Icons.notifications_active_rounded,
                                      color: AppColors.indigo,
                                      size: 18,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          _banner!.title,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w800,
                                            fontSize: 12.5,
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        Text(
                                          _banner!.body,
                                          style: const TextStyle(
                                            color: AppColors.muted,
                                            fontSize: 11,
                                          ),
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ],
                                    ),
                                  ),
                                  IconButton(
                                    visualDensity: VisualDensity.compact,
                                    icon: const Icon(Icons.close_rounded,
                                        size: 16, color: AppColors.muted),
                                    onPressed: _dismissBanner,
                                  ),
                                ],
                              ),
                            ),
                          ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: _BottomNavBar(
        selectedIndex: _selectedTab,
        pendingTodos: c.pendingTasksCount,
        onSelected: _selectTab,
      ),
    );
  }
}

class _HeaderBar extends StatelessWidget {
  const _HeaderBar({
    required this.controller,
    required this.syncDotColor,
    required this.onOpenMenu,
    required this.onOpenNotifications,
  });

  final StudyController controller;
  final Color syncDotColor;
  final VoidCallback onOpenMenu;
  final VoidCallback onOpenNotifications;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final notifCount = controller.notifications.length;
    final hasUrgent = controller.notifications.any((n) => n.urgent);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 14, 10),
      child: Row(
        children: [
          Hero(
            tag: 'sc-brand-badge',
            child: Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(11),
                gradient: const LinearGradient(
                  colors: [AppColors.indigo, AppColors.violet],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              ),
              alignment: Alignment.center,
              child: const Material(
                color: Colors.transparent,
                child: Text(
                  'SC',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'StudyCode AI',
                  style: TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 14.5,
                    letterSpacing: -0.3,
                  ),
                ),
                Text(
                  'HUB BELAJAR • TO-DO • CODING',
                  style: TextStyle(
                    color: AppColors.muted,
                    fontSize: 8,
                    letterSpacing: 1.0,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          Stack(
            children: [
              IconButton.filledTonal(
                onPressed: controller.isSignedIn
                    ? () => controller.syncNow()
                    : onOpenMenu,
                tooltip: controller.isSignedIn
                    ? 'Sinkronisasi Supabase'
                    : 'Masuk Akun',
                style: IconButton.styleFrom(
                  backgroundColor:
                      dark ? AppColors.surface : const Color(0xFFE9ECF5),
                ),
                icon: controller.syncStatus == SyncStatusKind.busy
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.sync_rounded, size: 18),
              ),
              Positioned(
                right: 7,
                top: 7,
                child: PulseGlow(
                  active: controller.syncStatus == SyncStatusKind.busy,
                  child: Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: syncDotColor,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: dark ? AppColors.ink : AppColors.lightBg,
                        width: 1.5,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(width: 4),
          Stack(
            children: [
              IconButton.filledTonal(
                onPressed: onOpenNotifications,
                tooltip: 'Notifikasi',
                style: IconButton.styleFrom(
                  backgroundColor:
                      dark ? AppColors.surface : const Color(0xFFE9ECF5),
                ),
                icon: const Icon(Icons.notifications_none_rounded, size: 19),
              ),
              if (notifCount > 0)
                Positioned(
                  right: 5,
                  top: 4,
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 220),
                    transitionBuilder: (child, anim) =>
                        ScaleTransition(scale: anim, child: child),
                    child: Container(
                      key: ValueKey(notifCount),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 4, vertical: 1),
                      decoration: BoxDecoration(
                        color: hasUrgent ? AppColors.rose : AppColors.indigo,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        notifCount > 9 ? '9+' : '$notifCount',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 8.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(width: 4),
          IconButton.filledTonal(
            onPressed: () => controller.setLightMode(!controller.lightMode),
            tooltip: 'Ganti Tema',
            style: IconButton.styleFrom(
              backgroundColor:
                  dark ? AppColors.surface : const Color(0xFFE9ECF5),
            ),
            icon: AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              transitionBuilder: (child, anim) => RotationTransition(
                turns: Tween(begin: 0.75, end: 1.0).animate(anim),
                child: FadeTransition(opacity: anim, child: child),
              ),
              child: Icon(
                controller.lightMode
                    ? Icons.dark_mode_outlined
                    : Icons.light_mode_outlined,
                key: ValueKey(controller.lightMode),
                size: 18,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BottomNavBar extends StatelessWidget {
  const _BottomNavBar({
    required this.selectedIndex,
    required this.pendingTodos,
    required this.onSelected,
  });

  final int selectedIndex;
  final int pendingTodos;
  final ValueChanged<int> onSelected;

  static const _items = [
    (Icons.home_rounded, 'Home'),
    (Icons.check_box_rounded, 'To-Do'),
    (Icons.auto_stories_rounded, 'Belajar'),
    (Icons.chat_bubble_rounded, 'Chat AI'),
    (Icons.menu_rounded, 'Menu'),
  ];

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      decoration: BoxDecoration(
        color: dark ? const Color(0xF50D1422) : const Color(0xF8FFFFFF),
        border: Border(
          top: BorderSide(
            color: dark ? AppColors.line : AppColors.lightBorder,
          ),
        ),
      ),
      padding: EdgeInsets.fromLTRB(
        8,
        7,
        8,
        MediaQuery.paddingOf(context).bottom + 7,
      ),
      child: Row(
        children: List.generate(_items.length, (i) {
          final item = _items[i];
          final active = i == selectedIndex;
          return Expanded(
            child: _MagneticNavItem(
              key: i == 4 ? const ValueKey('magnetic-menu-nav') : null,
              enabled: i == 4,
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => onSelected(i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  margin: const EdgeInsets.symmetric(horizontal: 2),
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  decoration: BoxDecoration(
                    color: active
                        ? AppColors.indigo.withValues(alpha: dark ? 0.18 : 0.11)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Stack(
                        clipBehavior: Clip.none,
                        children: [
                          AnimatedScale(
                            scale: active ? 1.12 : 1.0,
                            duration: const Duration(milliseconds: 200),
                            curve: Curves.easeOutBack,
                            child: Icon(
                              item.$1,
                              size: 20,
                              color:
                                  active ? AppColors.indigo : AppColors.muted,
                            ),
                          ),
                          if (i == 1 && pendingTodos > 0)
                            Positioned(
                              right: -9,
                              top: -4,
                              child: AnimatedSwitcher(
                                duration: const Duration(milliseconds: 200),
                                transitionBuilder: (child, anim) =>
                                    ScaleTransition(scale: anim, child: child),
                                child: Container(
                                  key: ValueKey(pendingTodos),
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 4, vertical: 1),
                                  decoration: BoxDecoration(
                                    color: AppColors.indigo,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(
                                    pendingTodos > 99 ? '99+' : '$pendingTodos',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 8,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        item.$2,
                        style: TextStyle(
                          color: active ? AppColors.indigo : AppColors.muted,
                          fontSize: 9.5,
                          fontWeight:
                              active ? FontWeight.w800 : FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }),
      ),
    );
  }
}

class _MagneticNavItem extends StatefulWidget {
  const _MagneticNavItem({
    required this.enabled,
    required this.child,
    super.key,
  });

  final bool enabled;
  final Widget child;

  @override
  State<_MagneticNavItem> createState() => _MagneticNavItemState();
}

class _MagneticNavItemState extends State<_MagneticNavItem> {
  final _pointerKey = GlobalKey();
  Offset _offset = Offset.zero;
  Alignment _glowCenter = Alignment.center;
  bool _pointerDown = false;
  bool _magneticActive = false;

  void _updatePointer(Offset localPosition) {
    final renderObject = _pointerKey.currentContext?.findRenderObject();
    if (renderObject is! RenderBox || !renderObject.hasSize) return;

    final size = renderObject.size;
    final x =
        ((localPosition.dx / size.width) * 2 - 1).clamp(-1.0, 1.0).toDouble();
    final y =
        ((localPosition.dy / size.height) * 2 - 1).clamp(-1.0, 1.0).toDouble();
    setState(() {
      _offset = Offset(x * 7, y * 7);
      _glowCenter = Alignment(x, y);
      _magneticActive = true;
    });
  }

  void _reset() {
    if (!_magneticActive) return;
    setState(() {
      _offset = Offset.zero;
      _glowCenter = Alignment.center;
      _magneticActive = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return widget.child;

    return MouseRegion(
      onHover: (event) => _updatePointer(event.localPosition),
      onExit: (_) {
        if (!_pointerDown) _reset();
      },
      child: Listener(
        key: _pointerKey,
        onPointerDown: (event) {
          _pointerDown = true;
          _updatePointer(event.localPosition);
        },
        onPointerMove: (event) {
          if (_pointerDown) _updatePointer(event.localPosition);
        },
        onPointerUp: (_) {
          _pointerDown = false;
          _reset();
        },
        onPointerCancel: (_) {
          _pointerDown = false;
          _reset();
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          transform: Matrix4.translationValues(_offset.dx, _offset.dy, 0),
          transformAlignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            boxShadow: !_magneticActive
                ? null
                : [
                    BoxShadow(
                      color: AppColors.indigo.withValues(alpha: 0.2),
                      blurRadius: 16,
                      spreadRadius: 1,
                    ),
                  ],
          ),
          child: Stack(
            children: [
              Positioned.fill(
                child: IgnorePointer(
                  child: AnimatedOpacity(
                    opacity: _magneticActive ? 1 : 0,
                    duration: const Duration(milliseconds: 180),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        gradient: RadialGradient(
                          center: _glowCenter,
                          radius: 1.2,
                          colors: [
                            AppColors.indigo.withValues(alpha: 0.24),
                            Colors.transparent,
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              widget.child,
            ],
          ),
        ),
      ),
    );
  }
}

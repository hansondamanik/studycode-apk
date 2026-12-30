import 'package:material_ui/material_ui.dart';

import '../services/app_config.dart';
import '../state/study_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';
import '../widgets/motion.dart';

class MenuScreen extends StatefulWidget {
  const MenuScreen({
    required this.controller,
    required this.onOpenCodingLab,
    required this.onOpenNotes,
    required this.onOpenTools,
    required this.onOpenSearch,
    required this.onSelectTab,
    this.onOpenSocial,
    super.key,
  });

  final StudyController controller;
  final VoidCallback onOpenCodingLab;
  final VoidCallback onOpenNotes;
  final VoidCallback onOpenTools;
  final VoidCallback onOpenSearch;
  final ValueChanged<int> onSelectTab;
  final VoidCallback? onOpenSocial;

  @override
  State<MenuScreen> createState() => _MenuScreenState();
}

class _MenuScreenState extends State<MenuScreen> {
  final _scrollController = ScrollController();

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  StudyController get controller => widget.controller;
  VoidCallback get onOpenCodingLab => widget.onOpenCodingLab;
  VoidCallback get onOpenNotes => widget.onOpenNotes;
  VoidCallback get onOpenTools => widget.onOpenTools;
  VoidCallback get onOpenSearch => widget.onOpenSearch;
  ValueChanged<int> get onSelectTab => widget.onSelectTab;

  Future<void> _openAuthSheet(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _AuthSheet(controller: controller),
    );
  }

  Future<void> _openAiConfigSheet(BuildContext context) async {
    final keyCtrl = TextEditingController(text: controller.apiKey);
    final proxyCtrl = TextEditingController(text: controller.proxyUrl);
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
                    'Konfigurasi Gemini AI',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Disimpan hanya di perangkat ini (tidak disinkronkan ke cloud). Model aktif: ${AppConfig.geminiModel}.',
                    style: TextStyle(color: AppColors.muted, fontSize: 10.5),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: keyCtrl,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: 'Gemini API Key',
                      hintText: 'AIza...',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: proxyCtrl,
                    keyboardType: TextInputType.url,
                    decoration: const InputDecoration(
                      labelText: 'Backend Proxy URL (Opsional)',
                      hintText: 'https://domainmu/api/gemini',
                    ),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: () => Navigator.of(context).pop(true),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.indigo,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 13),
                      ),
                      child: const Text('Simpan Konfigurasi'),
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
      await controller.saveAiSettings(
        newApiKey: keyCtrl.text,
        newProxyUrl: proxyCtrl.text,
      );
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Konfigurasi AI disimpan.')),
        );
      }
    }
    keyCtrl.dispose();
    proxyCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final syncColor = switch (c.syncStatus) {
      SyncStatusKind.success => AppColors.mint,
      SyncStatusKind.error => AppColors.rose,
      SyncStatusKind.busy => AppColors.amber,
      SyncStatusKind.idle => AppColors.muted,
    };

    return Stack(
      children: [
        SingleChildScrollView(
          controller: _scrollController,
          physics: kAppScrollPhysics,
          key: const PageStorageKey('menu'),
          padding: const EdgeInsets.fromLTRB(18, 6, 18, 84),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
          Text(
            'Pusat Fitur & Akun',
            style: Theme.of(context)
                .textTheme
                .titleLarge
                ?.copyWith(fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 3),
          const Text(
            'Sinkronisasi cloud, AI, dan ruang kerja belajarmu.',
            style: TextStyle(color: AppColors.muted, fontSize: 11),
          ),
          const SizedBox(height: 16),
          AppCard(
            padding: const EdgeInsets.all(15),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: syncColor.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(13),
                      ),
                      child: Icon(
                        c.isSignedIn
                            ? Icons.cloud_done_rounded
                            : Icons.cloud_outlined,
                        color: syncColor,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            c.isSignedIn
                                ? c.session!.email
                                : 'Akun Supabase (Belum Masuk)',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            c.syncMessage,
                            style: TextStyle(color: syncColor, fontSize: 10),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (!c.isSignedIn)
                  SizedBox(
                    width: double.infinity,
                    child: MagneticButton(
                      child: FilledButton.icon(
                        onPressed: () => _openAuthSheet(context),
                        icon: const Icon(Icons.login_rounded, size: 17),
                        label: const Text('Masuk / Daftar Supabase'),
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.indigo,
                          foregroundColor: Colors.white,
                          minimumSize: const Size(double.infinity, 42),
                        ),
                      ),
                    ),
                  )
                else
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton.icon(
                        onPressed: c.syncStatus == SyncStatusKind.busy
                            ? null
                            : () async {
                                final ok = await c.syncNow();
                                if (!context.mounted) return;
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      ok
                                          ? 'Data berhasil disinkronkan ke cloud!'
                                          : c.syncMessage,
                                    ),
                                  ),
                                );
                              },
                        icon: const Icon(Icons.cloud_upload_outlined, size: 16),
                        label: const Text('Push Sync'),
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.indigo,
                          foregroundColor: Colors.white,
                        ),
                      ),
                      FilledButton.tonalIcon(
                        onPressed: c.syncStatus == SyncStatusKind.busy
                            ? null
                            : () async {
                                final ok = await c.pullFromCloud();
                                if (!context.mounted) return;
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      ok
                                          ? 'Data terbaru berhasil ditarik dari cloud!'
                                          : c.syncMessage,
                                    ),
                                  ),
                                );
                              },
                        icon:
                            const Icon(Icons.cloud_download_outlined, size: 16),
                        label: const Text('Pull Cloud'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => c.signOut(),
                        icon: const Icon(Icons.logout_rounded, size: 16),
                        label: const Text('Keluar'),
                      ),
                    ],
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          AppCard(
            onTap: () => _openAiConfigSheet(context),
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: (c.hasAiConfig ? AppColors.mint : AppColors.amber)
                        .withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    Icons.key_rounded,
                    color: c.hasAiConfig ? AppColors.mint : AppColors.amber,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'API Key & Proxy AI',
                        style: TextStyle(
                            fontSize: 12, fontWeight: FontWeight.w800),
                      ),
                      Text(
                        c.proxyUrl.isNotEmpty
                            ? 'Backend Proxy aktif'
                            : (c.apiKey.isNotEmpty
                                ? 'Gemini API Key aktif'
                                : 'Belum dikonfigurasi'),
                        style: const TextStyle(
                            color: AppColors.muted, fontSize: 10),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right_rounded, color: AppColors.muted),
              ],
            ),
          ),
          const SizedBox(height: 10),
          AppCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: AppColors.indigo.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.palette_outlined,
                      color: AppColors.indigo),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Mode Terang',
                        style: TextStyle(
                            fontSize: 12, fontWeight: FontWeight.w800),
                      ),
                      Text(
                        c.lightMode ? 'Light Mode aktif' : 'Dark Mode aktif',
                        style: const TextStyle(
                            color: AppColors.muted, fontSize: 10),
                      ),
                    ],
                  ),
                ),
                Switch.adaptive(
                  value: c.lightMode,
                  onChanged: c.setLightMode,
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          const Text(
            'RUANG KERJA',
            style: TextStyle(
              color: AppColors.muted,
              fontSize: 10,
              letterSpacing: 1.2,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 9),
          ScrollRevealItem(
            index: 0,
            child: _MenuLinkTile(
              icon: Icons.widgets_rounded,
              title: 'Pusat Fitur (11 Tools)',
              subtitle:
                  'Goals, Exam Mode, Countdown, Habit, IPK, Napas, Planner & Backup',
              color: AppColors.violet,
              onTap: onOpenTools,
            ),
          ),
          if (widget.onOpenSocial != null) ...[
            const SizedBox(height: 9),
            ScrollRevealItem(
              index: 1,
              child: _MenuLinkTile(
                icon: Icons.groups_rounded,
                title: 'Teman & Komunitas',
                subtitle: c.isSignedIn
                    ? 'Chat real-time, grup belajar & bagikan progres'
                    : 'Masuk Supabase untuk terhubung dengan teman',
                color: AppColors.rose,
                onTap: widget.onOpenSocial!,
              ),
            ),
          ],
          const SizedBox(height: 9),
          ScrollRevealItem(
            index: 1,
            child: _MenuLinkTile(
              icon: Icons.search_rounded,
              title: 'Global Search',
              subtitle:
                  'Cari lintas semua tugas, catatan, flashcard & lainnya',
              color: AppColors.sky,
              onTap: onOpenSearch,
            ),
          ),
          const SizedBox(height: 9),
          ScrollRevealItem(
            index: 2,
            child: _MenuLinkTile(
              icon: Icons.terminal_rounded,
              title: 'Lab Coding & Snippet Vault',
              subtitle: '${c.snippets.length} snippet tersimpan',
              color: AppColors.sky,
              onTap: onOpenCodingLab,
            ),
          ),
          const SizedBox(height: 9),
          ScrollRevealItem(
            index: 3,
            child: _MenuLinkTile(
              icon: Icons.sticky_note_2_rounded,
              title: 'Catatan',
              subtitle: '${c.notes.length} catatan tersimpan',
              color: AppColors.amber,
              onTap: onOpenNotes,
            ),
          ),
          const SizedBox(height: 9),
          ScrollRevealItem(
            index: 4,
            child: _MenuLinkTile(
              icon: Icons.auto_stories_rounded,
              title: 'Pomodoro & Flashcard',
              subtitle: '${c.flashcards.length} kartu belajar',
              color: AppColors.indigo,
              onTap: () => onSelectTab(2),
            ),
          ),
          const SizedBox(height: 9),
          ScrollRevealItem(
            index: 5,
            child: _MenuLinkTile(
              icon: Icons.forum_rounded,
              title: 'Chat AI Bebas',
              subtitle: '${c.chatMessages.length} pesan dalam riwayat',
              color: AppColors.mint,
              onTap: () => onSelectTab(3),
            ),
          ),
          const SizedBox(height: 16),
          const AppCard(
            padding: EdgeInsets.all(14),
            child: Row(
              children: [
                Icon(Icons.info_outline_rounded,
                    color: AppColors.muted, size: 18),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'StudyCode AI • Flutter Mobile\nOffline-first • Supabase Sync • Gemini AI',
                    style: TextStyle(
                      color: AppColors.muted,
                      fontSize: 10,
                      height: 1.5,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
        Positioned(
          right: 18,
          bottom: 18,
          child: BackToTopButton(
            controller: _scrollController,
            threshold: 220,
            heroTag: 'menu-back-to-top',
          ),
        ),
      ],
    );
  }
}

class _MenuLinkTile extends StatelessWidget {
  const _MenuLinkTile({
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
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w800),
                ),
                Text(
                  subtitle,
                  style: const TextStyle(color: AppColors.muted, fontSize: 10),
                ),
              ],
            ),
          ),
          const Icon(Icons.chevron_right_rounded, color: AppColors.muted),
        ],
      ),
    );
  }
}

class _AuthSheet extends StatefulWidget {
  const _AuthSheet({required this.controller});

  final StudyController controller;

  @override
  State<_AuthSheet> createState() => _AuthSheetState();
}

class _AuthSheetState extends State<_AuthSheet> {
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  bool _register = false;
  String? _message;
  bool _isError = false;

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final email = _emailCtrl.text.trim();
    final pass = _passCtrl.text;
    if (!email.contains('@') || pass.length < 6) {
      setState(() {
        _isError = true;
        _message = 'Masukkan email valid dan password minimal 6 karakter.';
      });
      return;
    }

    setState(() => _message = null);
    if (_register) {
      final (err, info) = await widget.controller.signUp(email, pass);
      if (!mounted) return;
      if (err != null) {
        setState(() {
          _isError = true;
          _message = err;
        });
      } else if (widget.controller.isSignedIn) {
        Navigator.of(context).pop();
      } else {
        setState(() {
          _isError = false;
          _message = info ?? 'Silakan verifikasi email kamu.';
        });
      }
    } else {
      final err = await widget.controller.signIn(email, pass);
      if (!mounted) return;
      if (err != null) {
        setState(() {
          _isError = true;
          _message = err;
        });
      } else {
        Navigator.of(context).pop();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final busy = widget.controller.authBusy;
        return Padding(
          padding: EdgeInsets.only(
              bottom: MediaQuery.viewInsetsOf(context).bottom),
          child: Container(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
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
                  Text(
                    _register
                        ? 'Buat Akun StudyCode AI'
                        : 'Masuk ke Akun Supabase',
                    style: const TextStyle(
                        fontSize: 17, fontWeight: FontWeight.w900),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Data disinkronkan dengan tabel studycode_user_data (RLS).',
                    style: TextStyle(color: AppColors.muted, fontSize: 10.5),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _emailCtrl,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(
                      labelText: 'Email',
                      prefixIcon: Icon(Icons.email_outlined, size: 19),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _passCtrl,
                    obscureText: true,
                    onSubmitted: (_) => _submit(),
                    decoration: const InputDecoration(
                      labelText: 'Password',
                      prefixIcon: Icon(Icons.lock_outline_rounded, size: 19),
                    ),
                  ),
                  if (_message != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      _message!,
                      style: TextStyle(
                        color: _isError ? AppColors.rose : AppColors.mint,
                        fontSize: 11,
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: busy ? null : _submit,
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.indigo,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 13),
                      ),
                      child: busy
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : Text(_register ? 'Buat Akun' : 'Masuk'),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Center(
                    child: TextButton(
                      onPressed: busy
                          ? null
                          : () => setState(() {
                                _register = !_register;
                                _message = null;
                              }),
                      child: Text(
                        _register
                            ? 'Sudah punya akun? Masuk di sini'
                            : 'Belum punya akun? Daftar gratis',
                        style: const TextStyle(fontSize: 11.5),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

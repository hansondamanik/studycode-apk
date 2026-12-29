import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../models/study_models.dart';
import '../state/study_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';
import '../widgets/motion.dart';

class NotesScreen extends StatefulWidget {
  const NotesScreen({required this.controller, super.key});

  final StudyController controller;

  @override
  State<NotesScreen> createState() => _NotesScreenState();
}

class _NotesScreenState extends State<NotesScreen> {
  final _scrollController = ScrollController();
  String _search = '';
  String _categoryFilter = 'Semua';

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _openNote({StudyNote? existing, bool startInEdit = false}) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _NoteDetailPage(
          controller: widget.controller,
          existing: existing,
          startInEdit: startInEdit,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    return Scaffold(
      floatingActionButton: BackToTopButton(
        controller: _scrollController,
        threshold: 260,
        heroTag: 'notes-back-to-top',
      ),
      body: ListenableBuilder(
        listenable: c,
        builder: (context, _) {
          final q = _search.trim().toLowerCase();
          final filtered = c.notes.where((n) {
            if (_categoryFilter != 'Semua' && n.category != _categoryFilter) {
              return false;
            }
            if (q.isNotEmpty) {
              final hay = '${n.title} ${n.body} ${n.category}'.toLowerCase();
              if (!hay.contains(q)) return false;
            }
            return true;
          }).toList();

          return CustomScrollView(
            controller: _scrollController,
            physics: kAppScrollPhysics,
            slivers: [
              SliverAppBar(
                pinned: true,
                floating: false,
                elevation: 0,
                scrolledUnderElevation: 2,
                backgroundColor: Theme.of(context)
                    .scaffoldBackgroundColor
                    .withValues(alpha: 0.92),
                title: const Text(
                  'Catatan Belajar',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
                ),
                actions: [
                  Padding(
                    padding: const EdgeInsets.only(right: 12),
                    child: MagneticButton(
                      child: FilledButton.icon(
                        onPressed: () => _openNote(startInEdit: true),
                        icon: const Icon(Icons.add_rounded, size: 17),
                        label: const Text('Catatan'),
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.indigo,
                          foregroundColor: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              SliverPersistentHeader(
                pinned: true,
                delegate: StickyBlurHeaderDelegate(
                  height: 112,
                  padding: const EdgeInsets.fromLTRB(18, 6, 18, 8),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      TextField(
                        onChanged: (v) => setState(() => _search = v),
                        decoration: InputDecoration(
                          hintText: 'Cari catatan...',
                          prefixIcon:
                              const Icon(Icons.search_rounded, size: 19),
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
                            'Semua',
                            'Belajar',
                            'Coding',
                            'Proyek',
                            'Umum'
                          ].map((cat) {
                            final active = _categoryFilter == cat;
                            return Padding(
                              padding: const EdgeInsets.only(right: 7),
                              child: ChoiceChip(
                                label: Text(cat,
                                    style: const TextStyle(fontSize: 11)),
                                selected: active,
                                selectedColor: AppColors.indigo,
                                labelStyle: TextStyle(
                                  color:
                                      active ? Colors.white : AppColors.muted,
                                ),
                                onSelected: (_) =>
                                    setState(() => _categoryFilter = cat),
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (filtered.isEmpty)
                const SliverFillRemaining(
                  hasScrollBody: false,
                  child: EmptyStateView(
                    icon: Icons.sticky_note_2_outlined,
                    title: 'Belum ada catatan',
                    subtitle: 'Simpan ide, ringkasan, atau hasil Lab Coding.',
                    color: AppColors.sky,
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(18, 8, 18, 84),
                  sliver: SliverList.separated(
                    itemCount: filtered.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (context, i) {
                      final note = filtered[i];
                      final preview = stripMarkdownPlain(note.body);
                      return ScrollRevealItem(
                        key: ValueKey('note_${note.id}'),
                        index: i,
                        child: AppCard(
                          onTap: () => _openNote(existing: note),
                          padding: const EdgeInsets.all(15),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Hero(
                                      tag: 'note_title_${note.id}',
                                      child: Material(
                                        color: Colors.transparent,
                                        child: Text(
                                          note.title,
                                          style: const TextStyle(
                                            fontSize: 14.5,
                                            fontWeight: FontWeight.w800,
                                            letterSpacing: -0.2,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  TinyTag(
                                    label: note.category,
                                    color: AppColors.sky,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 7),
                              Text(
                                preview,
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: Theme.of(context).brightness ==
                                          Brightness.dark
                                      ? AppColors.textSecondaryDark
                                      : AppColors.textSecondaryLight,
                                  fontSize: 12.5,
                                  height: 1.5,
                                ),
                              ),
                              const SizedBox(height: 9),
                              Row(
                                children: [
                                  Text(
                                    'Diperbarui ${note.updatedAt}',
                                    style: const TextStyle(
                                        color: AppColors.muted, fontSize: 10),
                                  ),
                                  const Spacer(),
                                  const Text(
                                    'Baca ›',
                                    style: TextStyle(
                                      color: AppColors.indigo,
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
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

class _NoteDetailPage extends StatefulWidget {
  const _NoteDetailPage({
    required this.controller,
    this.existing,
    this.startInEdit = false,
  });

  final StudyController controller;
  final StudyNote? existing;
  final bool startInEdit;

  @override
  State<_NoteDetailPage> createState() => _NoteDetailPageState();
}

class _NoteDetailPageState extends State<_NoteDetailPage> {
  late final TextEditingController _titleCtrl;
  late final TextEditingController _bodyCtrl;
  late String _category;
  late bool _editing;
  StudyNote? _note;

  @override
  void initState() {
    super.initState();
    _note = widget.existing;
    _titleCtrl = TextEditingController(text: _note?.title ?? '');
    _bodyCtrl = TextEditingController(text: _note?.body ?? '');
    final cat = _note?.category ?? 'Belajar';
    _category =
        const ['Belajar', 'Coding', 'Proyek', 'Umum'].contains(cat)
            ? cat
            : 'Umum';
    _editing = widget.startInEdit || _note == null;
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _bodyCtrl.dispose();
    super.dispose();
  }

  Future<void> _save({bool switchToRead = true}) async {
    final title = _titleCtrl.text.trim().isEmpty
        ? 'Tanpa Judul'
        : _titleCtrl.text.trim();
    final body = _bodyCtrl.text.trim();
    if (_note == null) {
      await widget.controller.addNote(
        title: title,
        body: body,
        category: _category,
      );
      _note = widget.controller.notes.first;
    } else {
      _note!
        ..title = title
        ..body = body
        ..category = _category;
      await widget.controller.updateNote(_note!);
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Catatan disimpan.')),
    );
    if (switchToRead) {
      setState(() => _editing = false);
    }
  }

  Future<void> _delete() async {
    if (_note == null) return;
    await widget.controller.deleteNote(_note!.id);
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          _editing
              ? (_note == null ? 'Catatan Baru' : 'Edit Catatan')
              : 'Catatan Belajar',
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
        ),
        actions: [
          if (_note != null && _editing)
            IconButton(
              icon: const Icon(Icons.delete_outline_rounded,
                  color: AppColors.rose),
              tooltip: 'Hapus catatan',
              onPressed: _delete,
            ),
          if (_editing)
            Padding(
              padding: const EdgeInsets.only(right: 10),
              child: FilledButton.icon(
                onPressed: () => _save(switchToRead: true),
                icon: const Icon(Icons.check_rounded, size: 17),
                label: const Text('Simpan'),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.indigo,
                  foregroundColor: Colors.white,
                ),
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.only(right: 10),
              child: FilledButton.tonalIcon(
                onPressed: () => setState(() => _editing = true),
                icon: const Icon(Icons.edit_outlined, size: 16),
                label: const Text('Edit'),
              ),
            ),
        ],
      ),
      body: _editing ? _buildEditor() : _buildReader(dark),
    );
  }

  Widget _buildReader(bool dark) {
    final accent =
        dark ? AppColors.accentTextDark : AppColors.accentTextLight;
    return SingleChildScrollView(
      physics: kAppScrollPhysics,
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 36),
      child: AppCard(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                TinyTag(label: _category, color: accent),
                if (_note != null)
                  Text(
                    'Diperbarui ${_note!.updatedAt}',
                    style: const TextStyle(color: AppColors.muted, fontSize: 11),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            _note != null
                ? Hero(
                    tag: 'note_title_${_note!.id}',
                    child: Material(
                      color: Colors.transparent,
                      child: Text(
                        _titleCtrl.text.trim().isEmpty
                            ? 'Tanpa Judul'
                            : _titleCtrl.text.trim(),
                        style: TextStyle(
                          fontSize: 21,
                          height: 1.28,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.4,
                          color: dark
                              ? AppColors.textPrimaryDark
                              : AppColors.textPrimaryLight,
                        ),
                      ),
                    ),
                  )
                : Text(
                    _titleCtrl.text.trim().isEmpty
                        ? 'Tanpa Judul'
                        : _titleCtrl.text.trim(),
                    style: TextStyle(
                      fontSize: 21,
                      height: 1.28,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.4,
                      color: dark
                          ? AppColors.textPrimaryDark
                          : AppColors.textPrimaryLight,
                    ),
                  ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 14),
              child: Divider(
                height: 1,
                color: dark ? AppColors.line : AppColors.lightBorder,
              ),
            ),
            MarkdownLiteText(
              text: _bodyCtrl.text.trim().isEmpty
                  ? '_Catatan masih kosong. Ketuk **Edit** untuk mulai menulis._'
                  : _bodyCtrl.text,
              fontSize: 15,
              lineHeight: 1.72,
            ),
            const SizedBox(height: 18),
            Divider(
              height: 1,
              color: dark ? AppColors.line : AppColors.lightBorder,
            ),
            const SizedBox(height: 12),
            ListenableBuilder(
              listenable: widget.controller,
              builder: (context, _) {
                final busy = widget.controller.noteAiBusy;
                return Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.tonalIcon(
                      onPressed: busy || _bodyCtrl.text.trim().isEmpty
                          ? null
                          : () async {
                              try {
                                final tidy = await widget.controller
                                    .aiTidyNote(_titleCtrl.text, _bodyCtrl.text);
                                if (!mounted) return;
                                setState(() => _bodyCtrl.text = tidy);
                                await _save(switchToRead: true);
                              } catch (e) {
                                if (!mounted) return;
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(content: Text('$e')),
                                );
                              }
                            },
                      icon: const Icon(Icons.auto_fix_high_rounded, size: 16),
                      label: const Text('Rapikan AI',
                          style: TextStyle(fontSize: 11.5)),
                    ),
                    FilledButton.tonalIcon(
                      onPressed: busy || _bodyCtrl.text.trim().isEmpty
                          ? null
                          : () async {
                              try {
                                final count = await widget.controller
                                    .aiExtractTodosFromNote(
                                        _titleCtrl.text, _bodyCtrl.text);
                                if (!mounted) return;
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                        '$count tugas baru diekstrak ke To-Do!'),
                                  ),
                                );
                              } catch (e) {
                                if (!mounted) return;
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(content: Text('$e')),
                                );
                              }
                            },
                      icon: const Icon(Icons.add_task_rounded, size: 16),
                      label: const Text('Jadikan To-Do',
                          style: TextStyle(fontSize: 11.5)),
                    ),
                    OutlinedButton.icon(
                      onPressed: () {
                        Clipboard.setData(ClipboardData(
                            text: '# ${_titleCtrl.text}\n\n${_bodyCtrl.text}'));
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                              content: Text('Markdown catatan disalin!')),
                        );
                      },
                      icon: const Icon(Icons.copy_rounded, size: 15),
                      label: const Text('Salin',
                          style: TextStyle(fontSize: 11.5)),
                    ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEditor() {
    return SingleChildScrollView(
      physics: kAppScrollPhysics,
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 30),
      child: AppCard(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _titleCtrl,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              decoration: const InputDecoration(
                labelText: 'Judul Catatan',
              ),
            ),
            const SizedBox(height: 12),
            SmoothDropdown<String>(
              label: 'Kategori',
              value: _category,
              items: const ['Belajar', 'Coding', 'Proyek', 'Umum'],
              onChanged: (v) => setState(() => _category = v),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _bodyCtrl,
              minLines: 14,
              maxLines: null,
              style: const TextStyle(fontSize: 14.5, height: 1.65),
              decoration: const InputDecoration(
                labelText: 'Isi Catatan (mendukung Markdown)',
                hintText:
                    '### Judul Bagian\n- **Poin penting:** penjelasan\n> Analogi atau catatan khusus',
                alignLabelWithHint: true,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

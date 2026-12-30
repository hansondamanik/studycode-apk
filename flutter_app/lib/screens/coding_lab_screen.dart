import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../models/extra_models.dart';
import '../state/study_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';
import '../widgets/motion.dart';
import 'social_screen.dart';

const String kCStarterCode = '''#include <stdio.h>

int main() {
    printf("Halo, dunia!\\n");
    return 0;
}''';

/// Lightweight C syntax-highlighting controller that adapts to dark/light mode.
class CCodeEditingController extends TextEditingController {
  bool enableHighlight = false;
  bool isDark = true;

  static final RegExp _tokenRegex = RegExp(
    r'(/\*[\s\S]*?\*/)' // 1: block comment
    r'|(//[^\n]*)' // 2: line comment
    r'|("(?:\\.|[^"\\])*")' // 3: string literal
    r"|('(?:\\.|[^'\\])*')" // 4: char literal
    r'|(<[a-zA-Z0-9_./]+\.h>)' // 5: header include
    r'|(^\s*#[a-zA-Z_]+)' // 6: preprocessor directive
    r'|\b(auto|break|case|char|const|continue|default|do|double|else|enum|extern|float|for|goto|if|inline|int|long|register|restrict|return|short|signed|sizeof|static|struct|switch|typedef|union|unsigned|void|volatile|while)\b' // 7: keyword
    r'|\b(printf|scanf|puts|gets|fgets|fprintf|fscanf|sprintf|snprintf|putchar|getchar|malloc|calloc|realloc|free|strlen|strcpy|strncpy|strcmp|strcat|fopen|fclose|fread|fwrite|exit|atoi|atof|sqrt|pow|abs|main)\b' // 8: stdlib/function
    r'|\b(0x[0-9a-fA-F]+|\d+(?:\.\d+)?[fFlLuU]*)\b', // 9: number
    multiLine: true,
  );

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    if (!enableHighlight || text.isEmpty) {
      return TextSpan(text: text, style: style);
    }

    final commentColor =
        isDark ? const Color(0xFF7B8BA5) : const Color(0xFF64748B);
    final stringColor =
        isDark ? const Color(0xFF86EFAC) : const Color(0xFF047857);
    final preprocColor =
        isDark ? const Color(0xFFFCA5A5) : const Color(0xFFBE123C);
    final headerColor =
        isDark ? const Color(0xFFFCD34D) : const Color(0xFFB45309);
    final keywordColor =
        isDark ? const Color(0xFFC4B5FD) : const Color(0xFF6D28D9);
    final funcColor =
        isDark ? const Color(0xFF7DD3FC) : const Color(0xFF0369A1);
    final numberColor =
        isDark ? const Color(0xFFFDBA74) : const Color(0xFFC2410C);

    final children = <TextSpan>[];
    var cursor = 0;

    for (final match in _tokenRegex.allMatches(text)) {
      if (match.start > cursor) {
        children.add(
          TextSpan(text: text.substring(cursor, match.start), style: style),
        );
      }

      TextStyle? tokenStyle = style;
      if (match.group(1) != null || match.group(2) != null) {
        tokenStyle = style?.copyWith(
          color: commentColor,
          fontStyle: FontStyle.italic,
        );
      } else if (match.group(3) != null || match.group(4) != null) {
        tokenStyle = style?.copyWith(color: stringColor);
      } else if (match.group(5) != null) {
        tokenStyle = style?.copyWith(color: headerColor);
      } else if (match.group(6) != null) {
        tokenStyle = style?.copyWith(
          color: preprocColor,
          fontWeight: FontWeight.w700,
        );
      } else if (match.group(7) != null) {
        tokenStyle = style?.copyWith(
          color: keywordColor,
          fontWeight: FontWeight.w700,
        );
      } else if (match.group(8) != null) {
        tokenStyle = style?.copyWith(
          color: funcColor,
          fontWeight: FontWeight.w600,
        );
      } else if (match.group(9) != null) {
        tokenStyle = style?.copyWith(color: numberColor);
      }

      children.add(TextSpan(text: match.group(0), style: tokenStyle));
      cursor = match.end;
    }

    if (cursor < text.length) {
      children.add(TextSpan(text: text.substring(cursor), style: style));
    }

    return TextSpan(style: style, children: children);
  }
}

/// Auto-indents new lines (4 spaces inside `{ ... }`) for C editing.
class CAutoIndentFormatter extends TextInputFormatter {
  CAutoIndentFormatter({required this.enabled});

  final bool Function() enabled;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    if (!enabled()) return newValue;
    if (newValue.text.length != oldValue.text.length + 1) return newValue;

    final cursor = newValue.selection.baseOffset;
    if (cursor <= 0 || cursor > newValue.text.length) return newValue;
    if (newValue.text[cursor - 1] != '\n') return newValue;

    final before = newValue.text.substring(0, cursor - 1);
    final lineStart = before.lastIndexOf('\n') + 1;
    final prevLine = before.substring(lineStart);
    final indentMatch = RegExp(r'^[ \t]*').firstMatch(prevLine);
    final baseIndent = indentMatch?.group(0) ?? '';
    final trimmed = prevLine.trimRight();
    final extra = trimmed.endsWith('{') ? '    ' : '';
    final indent = '$baseIndent$extra';

    if (indent.isEmpty) return newValue;

    final updatedText =
        newValue.text.substring(0, cursor) +
        indent +
        newValue.text.substring(cursor);

    return TextEditingValue(
      text: updatedText,
      selection: TextSelection.collapsed(offset: cursor + indent.length),
    );
  }
}

class CodingLabScreen extends StatefulWidget {
  const CodingLabScreen({
    required this.controller,
    required this.onOpenSettings,
    super.key,
  });

  final StudyController controller;
  final VoidCallback onOpenSettings;

  @override
  State<CodingLabScreen> createState() => _CodingLabScreenState();
}

class _CodingLabScreenState extends State<CodingLabScreen> {
  final _questionCtrl = TextEditingController();
  final _codeCtrl = CCodeEditingController();
  final _stdinCtrl = TextEditingController();
  String _language = 'Dart';
  String _level = 'Menengah';
  String _outputTitle = '';
  String _outputText = '';
  int _tab = 0; // 0 = Lab, 1 = Snippet Vault

  static const _languages = [
    'Dart',
    'Python',
    'JavaScript',
    'TypeScript',
    'HTML/CSS',
    'Java',
    'C',
    'C++',
    'SQL',
    'Go',
  ];

  bool get _isC => _language == 'C';

  @override
  void dispose() {
    _questionCtrl.dispose();
    _codeCtrl.dispose();
    _stdinCtrl.dispose();
    super.dispose();
  }

  void _onLanguageChanged(String next) {
    setState(() {
      _language = next;
      _codeCtrl.enableHighlight = next == 'C';
      if (next == 'C' && _codeCtrl.text.trim().isEmpty) {
        _codeCtrl.text = kCStarterCode;
        _codeCtrl.selection =
            TextSelection.collapsed(offset: _codeCtrl.text.length);
      }
    });
  }

  void _loadCStarter() {
    setState(() {
      _language = 'C';
      _codeCtrl.enableHighlight = true;
      _codeCtrl.text = kCStarterCode;
      _codeCtrl.selection =
          TextSelection.collapsed(offset: _codeCtrl.text.length);
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Template kode C (.c) dimuat!')),
    );
  }

  Future<void> _runAction(String label, String prompt) async {
    if (_codeCtrl.text.trim().isEmpty && _questionCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Isi kode/error atau konteks topik terlebih dahulu.'),
        ),
      );
      return;
    }
    setState(() {
      _outputTitle = '$label (${_isC ? 'C • .c' : _language} • $_level)';
      _outputText = '';
    });
    try {
      final reply = await widget.controller.runCodingAssistant(
        actionLabel: label,
        taskPrompt: prompt,
        language: _language,
        level: _level,
        code: _codeCtrl.text,
        question: _questionCtrl.text,
        stdinInput: _stdinCtrl.text,
      );
      if (!mounted) return;
      setState(() => _outputText = reply);
    } catch (e) {
      if (!mounted) return;
      setState(() => _outputText = 'Error: $e');
    }
  }

  Future<void> _saveSnippet() async {
    if (_codeCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Kolom kode masih kosong.')),
      );
      return;
    }
    await widget.controller.addSnippet(
      title: _questionCtrl.text.trim().isEmpty
          ? 'Snippet $_language'
          : _questionCtrl.text.trim(),
      lang: _language,
      code: _codeCtrl.text,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Disimpan ke Snippet Vault!')),
    );
  }

  Future<void> _saveOutputToNote() async {
    if (_outputText.trim().isEmpty) return;
    await widget.controller.addNote(
      title: _outputTitle.isEmpty ? 'Analisis Coding' : _outputTitle,
      category: 'Coding',
      body: _outputText,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Analisis disimpan ke Catatan!')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    _codeCtrl.isDark = Theme.of(context).brightness == Brightness.dark;
    _codeCtrl.enableHighlight = _isC;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Lab Coding',
          style: TextStyle(fontWeight: FontWeight.w900, fontSize: 18),
        ),
      ),
      body: ListenableBuilder(
        listenable: c,
        builder: (context, _) {
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 4, 18, 12),
                child: SegmentedButton<int>(
                  segments: [
                    const ButtonSegment(
                      value: 0,
                      icon: Icon(Icons.terminal_rounded, size: 17),
                      label: Text('Lab AI'),
                    ),
                    ButtonSegment(
                      value: 1,
                      icon: const Icon(Icons.code_rounded, size: 17),
                      label: Text('Vault (${c.snippets.length})'),
                    ),
                  ],
                  selected: {_tab},
                  onSelectionChanged: (v) => setState(() => _tab = v.first),
                ),
              ),
              Expanded(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 240),
                  switchInCurve: kSmoothCurve,
                  switchOutCurve: kSmoothCurve,
                  transitionBuilder: (child, anim) => FadeTransition(
                    opacity: anim,
                    child: SlideTransition(
                      position: Tween<Offset>(
                        begin: const Offset(0.03, 0),
                        end: Offset.zero,
                      ).animate(anim),
                      child: child,
                    ),
                  ),
                  child: KeyedSubtree(
                    key: ValueKey(_tab),
                    child: _tab == 0 ? _buildLabView(c) : _buildVaultView(c),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildLabView(StudyController c) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return SingleChildScrollView(
      physics: kAppScrollPhysics,
      padding: const EdgeInsets.fromLTRB(18, 0, 18, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!c.hasAiConfig) ...[
            AppCard(
              borderColor: AppColors.amber.withValues(alpha: 0.4),
              padding: const EdgeInsets.all(12),
              onTap: () {
                Navigator.of(context).pop();
                widget.onOpenSettings();
              },
              child: const Row(
                children: [
                  Icon(Icons.key_rounded, color: AppColors.amber, size: 18),
                  SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      'Atur Gemini API Key / Proxy URL di Menu agar fitur AI Lab Coding aktif.',
                      style: TextStyle(color: AppColors.amber, fontSize: 10.5),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: SmoothDropdown<String>(
                  label: 'Bahasa',
                  value: _language,
                  items: _languages,
                  itemLabel: (l) => l == 'C' ? 'C (.c)' : l,
                  onChanged: _onLanguageChanged,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: SmoothDropdown<String>(
                  label: 'Level',
                  value: _level,
                  items: const ['Pemula', 'Menengah', 'Lanjut'],
                  onChanged: (v) => setState(() => _level = v),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (_isC) ...[
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                TinyTag(
                  label: 'main.c',
                  color: AppColors.sky,
                  icon: Icons.description_outlined,
                ),
                const TinyTag(
                  label: 'gcc • auto-indent & highlight',
                  color: AppColors.mint,
                  icon: Icons.auto_awesome_rounded,
                ),
                TextButton.icon(
                  onPressed: _loadCStarter,
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  icon: const Icon(Icons.restore_rounded, size: 15),
                  label: const Text('Template C',
                      style: TextStyle(fontSize: 11)),
                ),
              ],
            ),
            const SizedBox(height: 6),
          ],
          TextField(
            controller: _questionCtrl,
            decoration: InputDecoration(
              labelText: 'Judul / Konteks / Topik',
              hintText: _isC
                  ? 'mis. Program hitung faktorial dengan fungsi rekursif'
                  : 'mis. NullPointerException saat parsing JSON',
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _codeCtrl,
            minLines: _isC ? 8 : 6,
            maxLines: 16,
            inputFormatters: [CAutoIndentFormatter(enabled: () => _isC)],
            style: TextStyle(
              fontFamily: 'monospace',
              fontSize: 12.5,
              height: 1.5,
              color: dark
                  ? AppColors.textPrimaryDark
                  : AppColors.textPrimaryLight,
            ),
            decoration: InputDecoration(
              labelText: _isC ? 'Editor Kode C (main.c)' : 'Kode atau Pesan Error',
              alignLabelWithHint: true,
              hintText: _isC
                  ? '#include <stdio.h>\nint main() { ... }'
                  : 'Tempel kode atau error di sini...',
            ),
          ),
          if (_isC) ...[
            const SizedBox(height: 10),
            TextField(
              controller: _stdinCtrl,
              minLines: 1,
              maxLines: 3,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
              decoration: const InputDecoration(
                labelText: 'Input stdin untuk scanf() (opsional)',
                hintText: 'Contoh: 5 atau Halo 2026',
                prefixIcon: Icon(Icons.keyboard_outlined, size: 18),
              ),
            ),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (_isC)
                MagneticButton(
                  glowColor: AppColors.mint,
                  child: FilledButton.icon(
                    onPressed: c.codingBusy
                        ? null
                        : () => _runAction(
                              'Simulasi Output (gcc)',
                              'Bertindaklah sebagai compiler gcc (C99/C11) dan terminal Linux. '
                                  '1) Periksa sintaks kode C berikut terlebih dahulu. Jika ada error/warning kompilasi, '
                                  'tampilkan format error bergaya gcc seperti `main.c:baris:kolom: error: ...` '
                                  'beserta penjelasan ramah dalam bahasa Indonesia dan kode perbaikan lengkap dalam ```c. '
                                  '2) Jika valid, simulasikan eksekusi `printf`/`scanf` secara akurat (gunakan stdin bila tersedia) '
                                  'dan tampilkan output tepat di dalam blok ```text.',
                            ),
                    icon: const Icon(Icons.play_arrow_rounded, size: 18),
                    label: const Text('Simulasi gcc'),
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF059669),
                      foregroundColor: Colors.white,
                    ),
                  ),
                ),
              MagneticButton(
                child: FilledButton.icon(
                  onPressed: c.codingBusy
                      ? null
                      : () => _runAction(
                            'Jelaskan Kode',
                            'Jelaskan alur kerja kode ini langkah demi langkah beserta konsep utamanya.',
                          ),
                  icon: const Icon(Icons.lightbulb_outline_rounded, size: 16),
                  label: const Text('Jelaskan'),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.indigo,
                    foregroundColor: Colors.white,
                  ),
                ),
              ),
              FilledButton.tonalIcon(
                onPressed: c.codingBusy
                    ? null
                    : () => _runAction(
                          'Perbaiki Bug',
                          'Temukan akar masalah/bug, jelaskan penyebabnya, lalu berikan kode versi lengkap yang sudah diperbaiki.',
                        ),
                icon: const Icon(Icons.bug_report_outlined, size: 16),
                label: const Text('Debug'),
              ),
              FilledButton.tonalIcon(
                onPressed: c.codingBusy
                    ? null
                    : () => _runAction(
                          'Optimasi Kode',
                          'Refactor dan optimalkan kode ini agar lebih bersih, aman, dan efisien.',
                        ),
                icon: const Icon(Icons.auto_fix_high_rounded, size: 16),
                label: const Text('Optimasi'),
              ),
              OutlinedButton.icon(
                onPressed: c.codingBusy
                    ? null
                    : () => _runAction(
                          'Tantangan Coding',
                          'Buatkan 1 soal latihan coding yang menarik sesuai bahasa, level, dan konteks di atas.',
                        ),
                icon: const Icon(Icons.emoji_events_outlined, size: 16),
                label: const Text('Tantangan'),
              ),
              OutlinedButton.icon(
                onPressed: c.codingBusy
                    ? null
                    : () => _runAction(
                          'Quick Error Explainer',
                          'Tanpa basa-basi panjang, jelaskan pesan error/kode ini dalam 2 poin singkat: (1) Akar Masalah, dan (2) Baris Perbaikan Singkat.',
                        ),
                icon: const Icon(Icons.bolt_rounded, size: 16),
                label: const Text('Quick Error'),
              ),
              OutlinedButton.icon(
                onPressed: _saveSnippet,
                icon: const Icon(Icons.bookmark_add_outlined, size: 16),
                label: const Text('Simpan ke Vault'),
              ),
              OutlinedButton.icon(
                onPressed: () {
                  final code = _codeCtrl.text.trim();
                  if (code.isEmpty) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Tulis atau tempel kode terlebih dahulu.'),
                      ),
                    );
                    return;
                  }
                  final ext = _isC ? 'main.c' : _language;
                  final payload = _questionCtrl.text.trim().isNotEmpty
                      ? '// ${_questionCtrl.text.trim()} ($ext)\n$code'
                      : '// $ext\n$code';
                  showShareToSocialSheet(
                    context,
                    c,
                    title: 'Bagikan Kode ke Teman',
                    content: payload,
                    messageType: 'code',
                  );
                },
                icon: const Icon(Icons.share_rounded, size: 16),
                label: const Text('Bagikan Kode'),
              ),
              OutlinedButton.icon(
                onPressed: () async {
                  if (_codeCtrl.text.trim().isEmpty &&
                      _questionCtrl.text.trim().isEmpty) {
                    return;
                  }
                  await c.saveCodingWorkspace(
                    name: _questionCtrl.text.trim().isEmpty
                        ? 'Workspace $_language'
                        : _questionCtrl.text.trim(),
                    lang: _language,
                    level: _level,
                    code: _codeCtrl.text,
                    question: _questionCtrl.text,
                  );
                  if (!mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Workspace disimpan!')),
                  );
                },
                icon: const Icon(Icons.save_outlined, size: 16),
                label: const Text('Simpan Workspace'),
              ),
            ],
          ),
          if (c.extra.workspaces.isNotEmpty) ...[
            const SizedBox(height: 12),
            const Text(
              'WORKSPACE TERSIMPAN',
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
                children: c.extra.workspaces.map((ws) {
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: InputChip(
                      label: Text('${ws.name} (${ws.lang})',
                          style: const TextStyle(fontSize: 11)),
                      onPressed: () {
                        setState(() {
                          _language = _languages.contains(ws.lang)
                              ? ws.lang
                              : _language;
                          _codeCtrl.enableHighlight = _language == 'C';
                          _level = const {'Pemula', 'Menengah', 'Lanjut'}
                                  .contains(ws.level)
                              ? ws.level
                              : _level;
                          _questionCtrl.text = ws.question;
                          _codeCtrl.text = ws.code;
                        });
                      },
                      onDeleted: () => c.deleteCodingWorkspace(ws.id),
                    ),
                  );
                }).toList(),
              ),
            ),
          ],
          const SizedBox(height: 16),
          if (c.codingBusy)
            const AppCard(
              padding: EdgeInsets.all(18),
              child: Row(
                children: [
                  SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  SizedBox(width: 12),
                  Expanded(
                    child: Text('Mentor AI / gcc virtual sedang memeriksa kode...'),
                  ),
                ],
              ),
            )
          else if (_outputText.isNotEmpty)
            AppCard(
              padding: const EdgeInsets.all(15),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          _outputTitle,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: AppColors.sky,
                          ),
                        ),
                      ),
                      TextButton.icon(
                        onPressed: _saveOutputToNote,
                        icon: const Icon(Icons.note_add_outlined, size: 15),
                        label: const Text('Ke Catatan',
                            style: TextStyle(fontSize: 10.5)),
                      ),
                    ],
                  ),
                  if (extractFirstCodeBlock(_outputText) != null) ...[
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: () {
                          final fixed = extractFirstCodeBlock(_outputText);
                          if (fixed == null) return;
                          setState(() => _codeCtrl.text = fixed);
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content:
                                  Text('Kode perbaikan diterapkan ke editor!'),
                            ),
                          );
                        },
                        icon: const Icon(Icons.check_circle_outline_rounded,
                            size: 15, color: AppColors.mint),
                        label: const Text(
                          'Terapkan Kode Perbaikan',
                          style: TextStyle(fontSize: 11, color: AppColors.mint),
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 8),
                  MarkdownLiteText(
                    text: _outputText,
                    fontSize: 13.5,
                    lineHeight: 1.62,
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildVaultView(StudyController c) {
    if (c.snippets.isEmpty) {
      return const EmptyStateView(
        icon: Icons.code_off_rounded,
        title: 'Snippet Vault kosong',
        subtitle: 'Simpan potongan kode penting dari Lab AI ke sini.',
        color: AppColors.sky,
      );
    }

    return ListView.separated(
      physics: kAppScrollPhysics,
      padding: const EdgeInsets.fromLTRB(18, 0, 18, 28),
      itemCount: c.snippets.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final snip = c.snippets[index];
        return ScrollRevealItem(
          key: ValueKey('snip_${snip.id}'),
          index: index,
          child: AppCard(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        snip.title,
                        style: const TextStyle(
                            fontSize: 12.5, fontWeight: FontWeight.w800),
                      ),
                    ),
                    TinyTag(
                      label: snip.lang == 'C' ? 'C (.c)' : snip.lang,
                      color: AppColors.sky,
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0A101D),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: SelectableText(
                    snip.code,
                    maxLines: 8,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 11,
                      color: Color(0xFFE6EDF7),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Text(
                      snip.createdAt,
                      style:
                          const TextStyle(color: AppColors.muted, fontSize: 10),
                    ),
                    const Spacer(),
                    TextButton.icon(
                      onPressed: () {
                        setState(() {
                          _language = _languages.contains(snip.lang)
                              ? snip.lang
                              : _language;
                          _codeCtrl.enableHighlight = _language == 'C';
                          _questionCtrl.text = snip.title;
                          _codeCtrl.text = snip.code;
                          _tab = 0;
                        });
                      },
                      icon: const Icon(Icons.open_in_new_rounded, size: 14),
                      label: const Text('Buka', style: TextStyle(fontSize: 11)),
                    ),
                    IconButton(
                      icon: const Icon(Icons.copy_rounded, size: 16),
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: snip.code));
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Snippet disalin!')),
                        );
                      },
                    ),
                    IconButton(
                      icon: const Icon(Icons.delete_outline_rounded,
                          size: 16, color: AppColors.rose),
                      onPressed: () => c.deleteSnippet(snip.id),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

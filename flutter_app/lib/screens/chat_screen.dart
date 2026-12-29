import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../models/study_models.dart';
import '../state/study_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';
import '../widgets/motion.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({
    required this.controller,
    required this.onOpenSettings,
    super.key,
  });

  final StudyController controller;
  final VoidCallback onOpenSettings;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _PendingAttachment {
  _PendingAttachment({
    required this.attachment,
    this.previewBytes,
  });

  final ChatAttachment attachment;
  final Uint8List? previewBytes;
}

class _ChatScreenState extends State<ChatScreen> {
  static const _maxPendingFiles = 8;
  static const _maxBinaryBytes = 14 * 1024 * 1024;
  static const _maxTextChars = 150000;

  static const _imageMime = <String, String>{
    'png': 'image/png',
    'jpg': 'image/jpeg',
    'jpeg': 'image/jpeg',
    'webp': 'image/webp',
    'heic': 'image/heic',
    'heif': 'image/heif',
  };
  static const _audioMime = <String, String>{
    'mp3': 'audio/mp3',
    'wav': 'audio/wav',
    'ogg': 'audio/ogg',
    'm4a': 'audio/m4a',
    'aac': 'audio/aac',
    'flac': 'audio/flac',
  };
  static const _videoMime = <String, String>{
    'mp4': 'video/mp4',
    'mpeg': 'video/mpeg',
    'mov': 'video/quicktime',
    'webm': 'video/webm',
    '3gp': 'video/3gpp',
  };
  static const _textExts = <String>{
    'txt',
    'md',
    'markdown',
    'csv',
    'tsv',
    'json',
    'html',
    'htm',
    'css',
    'scss',
    'js',
    'mjs',
    'ts',
    'jsx',
    'tsx',
    'dart',
    'py',
    'cpp',
    'cc',
    'c',
    'h',
    'java',
    'kt',
    'go',
    'rs',
    'php',
    'rb',
    'sql',
    'xml',
    'yaml',
    'yml',
    'toml',
    'ini',
    'log',
    'sh',
    'ps1',
  };

  final _inputCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  final SpeechToText _speech = SpeechToText();
  final List<_PendingAttachment> _pending = [];

  bool _includeContext = true;
  bool _showQuickPrompts = false;
  bool _speechReady = false;
  bool _isListening = false;
  String? _speechLocaleId;
  String _baseTextBeforeListen = '';

  @override
  void dispose() {
    if (_isListening) {
      _speech.stop();
    }
    _inputCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _showSnack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent,
          duration: const Duration(milliseconds: 340),
          curve: kScrollCurve,
        );
      }
    });
  }

  String _formatBytes(int bytes) {
    if (bytes <= 0) return '0 B';
    const units = ['B', 'KB', 'MB', 'GB'];
    var size = bytes.toDouble();
    var unitIdx = 0;
    while (size >= 1024 && unitIdx < units.length - 1) {
      size /= 1024;
      unitIdx++;
    }
    return '${size.toStringAsFixed(unitIdx == 0 ? 0 : 1)} ${units[unitIdx]}';
  }

  Future<void> _showAttachMenu() async {
    if (_pending.length >= _maxPendingFiles) {
      _showSnack('Maksimal $_maxPendingFiles lampiran per pesan.');
      return;
    }

    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) {
        final dark = Theme.of(context).brightness == Brightness.dark;
        return Container(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 22),
          decoration: BoxDecoration(
            color: dark ? AppColors.surface : Colors.white,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 38,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 14),
                  decoration: BoxDecoration(
                    color: AppColors.muted.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                ListTile(
                  leading: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: AppColors.indigo.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.image_outlined,
                        color: AppColors.indigo),
                  ),
                  title: const Text(
                    'Gambar / Foto',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                  ),
                  subtitle: const Text(
                    'PNG, JPG, WebP, HEIC (maks. 14 MB)',
                    style: TextStyle(color: AppColors.muted, fontSize: 11),
                  ),
                  onTap: () => Navigator.of(context).pop('image'),
                ),
                ListTile(
                  leading: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: AppColors.sky.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.insert_drive_file_outlined,
                        color: AppColors.sky),
                  ),
                  title: const Text(
                    'Dokumen / File Kode / Audio',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                  ),
                  subtitle: const Text(
                    'PDF, TXT, MD, CSV, JSON, kode, MP3, MP4',
                    style: TextStyle(color: AppColors.muted, fontSize: 11),
                  ),
                  onTap: () => Navigator.of(context).pop('any'),
                ),
              ],
            ),
          ),
        );
      },
    );

    if (choice == null || !mounted) return;
    await _pickFiles(choice == 'image' ? FileType.image : FileType.any);
  }

  Future<void> _pickFiles(FileType type) async {
    try {
      final picked = await FilePicker.pickFiles(type: type);
      if (picked.isEmpty || !mounted) return;

      var added = 0;
      for (final file in picked) {
        if (_pending.length >= _maxPendingFiles) {
          _showSnack('Maksimal $_maxPendingFiles lampiran per pesan.');
          break;
        }
        final ext = (file.extension ?? '').toLowerCase();
        final size = await file.length() ?? 0;
        if (size > _maxBinaryBytes) {
          _showSnack('File "${file.name}" melebihi batas 14 MB.');
          continue;
        }

        final bytes = await file.readAsBytes();
        if (bytes.length > _maxBinaryBytes) {
          _showSnack('File "${file.name}" melebihi batas 14 MB.');
          continue;
        }

        ChatAttachment attachment;
        Uint8List? previewBytes;

        if (_textExts.contains(ext)) {
          var content = utf8.decode(bytes, allowMalformed: true);
          if (content.length > _maxTextChars) {
            content =
                '${content.substring(0, _maxTextChars)}\n\n[...teks dipotong karena terlalu panjang...]';
          }
          attachment = ChatAttachment(
            name: file.name,
            mimeType: 'text/plain',
            size: bytes.length,
            textContent: content,
          );
        } else {
          final mime = _imageMime[ext] ??
              (ext == 'pdf' ? 'application/pdf' : null) ??
              _audioMime[ext] ??
              _videoMime[ext] ??
              (type == FileType.image ? 'image/jpeg' : null);

          if (mime == null) {
            _showSnack(
              'Format "${file.name}" belum didukung langsung. Coba PDF, gambar, teks/kode, audio, atau video.',
            );
            continue;
          }

          if (mime.startsWith('image/')) {
            previewBytes = bytes;
          }
          attachment = ChatAttachment(
            name: file.name,
            mimeType: mime,
            size: bytes.length,
            base64Data: base64Encode(bytes),
          );
        }

        _pending.add(
          _PendingAttachment(
            attachment: attachment,
            previewBytes: previewBytes,
          ),
        );
        added++;
      }

      if (added > 0 && mounted) {
        setState(() {});
      }
    } catch (e) {
      _showSnack('Gagal memilih file: $e');
    }
  }

  Future<void> _toggleMic() async {
    if (_isListening) {
      await _speech.stop();
      if (mounted) setState(() => _isListening = false);
      return;
    }

    try {
      if (!_speechReady) {
        final available = await _speech.initialize(
          onStatus: (status) {
            if (!mounted) return;
            if (status == 'done' || status == 'notListening') {
              setState(() => _isListening = false);
            }
          },
          onError: (error) {
            if (!mounted) return;
            setState(() => _isListening = false);
            _showSnack('Mikrofon: ${error.errorMsg}');
          },
        );
        if (!available) {
          _showSnack(
            'Izin mikrofon ditolak atau layanan suara tidak tersedia di perangkat ini.',
          );
          return;
        }
        _speechReady = true;
        final locales = await _speech.locales();
        for (final locale in locales) {
          final id = locale.localeId.toLowerCase();
          if (id == 'id_id' || id == 'id-id' || id.startsWith('id')) {
            _speechLocaleId = locale.localeId;
            break;
          }
        }
      }

      _baseTextBeforeListen = _inputCtrl.text.trim();
      setState(() => _isListening = true);

      await _speech.listen(
        onResult: (result) {
          if (!mounted) return;
          final words = result.recognizedWords.trim();
          final combined = _baseTextBeforeListen.isEmpty
              ? words
              : (words.isEmpty
                  ? _baseTextBeforeListen
                  : '$_baseTextBeforeListen $words');
          _inputCtrl.value = TextEditingValue(
            text: combined,
            selection: TextSelection.collapsed(offset: combined.length),
          );
        },
        listenOptions: SpeechListenOptions(
          partialResults: true,
          listenMode: ListenMode.dictation,
          localeId: _speechLocaleId,
          pauseFor: const Duration(seconds: 4),
          listenFor: const Duration(seconds: 60),
          cancelOnError: true,
        ),
      );
    } catch (e) {
      if (mounted) setState(() => _isListening = false);
      _showSnack('Gagal mengaktifkan mikrofon: $e');
    }
  }

  Future<void> _send([String? preset]) async {
    if (_isListening) {
      await _speech.stop();
      if (mounted) setState(() => _isListening = false);
    }

    final text = (preset ?? _inputCtrl.text).trim();
    final attachments =
        preset == null ? _pending.map((p) => p.attachment).toList() : const <ChatAttachment>[];

    if ((text.isEmpty && attachments.isEmpty) || widget.controller.chatBusy) {
      return;
    }

    if (preset == null) {
      _inputCtrl.clear();
      setState(() => _pending.clear());
    }

    _scrollToBottom();
    final err = await widget.controller.sendChatMessage(
      text,
      includeContext: _includeContext,
      attachments: attachments,
    );
    _scrollToBottom();
    if (err != null) {
      _showSnack(err);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final messages = c.chatMessages;
    final dark = Theme.of(context).brightness == Brightness.dark;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 6, 12, 8),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Chat AI Bebas',
                      style: Theme.of(context)
                          .textTheme
                          .titleLarge
                          ?.copyWith(fontWeight: FontWeight.w900),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      c.hasAiConfig
                          ? 'Model aktif • siap berdiskusi'
                          : 'Konfigurasi Gemini API Key di Menu',
                      style: TextStyle(
                        color: c.hasAiConfig ? AppColors.mint : AppColors.amber,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: () =>
                    setState(() => _showQuickPrompts = !_showQuickPrompts),
                tooltip: 'Prompt cepat',
                icon: Icon(
                  Icons.bolt_rounded,
                  size: 19,
                  color: _showQuickPrompts ? AppColors.indigo : AppColors.muted,
                ),
              ),
              FilterChip(
                label: const Text('Konteks', style: TextStyle(fontSize: 10)),
                selected: _includeContext,
                visualDensity: VisualDensity.compact,
                onSelected: (v) => setState(() => _includeContext = v),
              ),
              if (messages.isNotEmpty)
                IconButton(
                  onPressed: c.clearChat,
                  tooltip: 'Hapus riwayat chat',
                  icon: const Icon(Icons.delete_outline_rounded,
                      size: 19, color: AppColors.muted),
                ),
            ],
          ),
        ),
        if (!c.hasAiConfig)
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 8),
            child: AppCard(
              borderColor: AppColors.amber.withValues(alpha: 0.4),
              padding: const EdgeInsets.all(12),
              onTap: widget.onOpenSettings,
              child: const Row(
                children: [
                  Icon(Icons.key_rounded, color: AppColors.amber, size: 19),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Masukkan Gemini API Key atau Proxy URL di tab Menu untuk mengaktifkan Chat AI.',
                      style: TextStyle(fontSize: 10.5, color: AppColors.amber),
                    ),
                  ),
                  Icon(Icons.chevron_right_rounded, color: AppColors.amber),
                ],
              ),
            ),
          ),
        Expanded(
          child: messages.isEmpty
              ? ListView(
                  padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
                  children: [
                    const EmptyStateView(
                      icon: Icons.auto_awesome_rounded,
                      title: 'Mulai obrolan belajar',
                      subtitle:
                          'Tanyakan konsep coding, kirim foto/file materi, atau gunakan mikrofon untuk berbicara.',
                      color: AppColors.indigo,
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      alignment: WrapAlignment.center,
                      children: [
                        _SuggestionChip(
                          label: 'Prioritaskan tugasku hari ini',
                          onTap: () => _send(
                            'Bantu saya memprioritaskan tugas aktif hari ini secara singkat dan realistis.',
                          ),
                        ),
                        _SuggestionChip(
                          label: 'Jelaskan konsep async/await Dart',
                          onTap: () => _send(
                            'Jelaskan konsep async/await di Dart dengan contoh kode sederhana.',
                          ),
                        ),
                        _SuggestionChip(
                          label: 'Buatkan 3 ide latihan SQL',
                          onTap: () => _send(
                            'Buatkan 3 soal latihan SQL tingkat pemula beserta jawabannya.',
                          ),
                        ),
                      ],
                    ),
                  ],
                )
              : ListView.builder(
                  controller: _scrollCtrl,
                  physics: kAppScrollPhysics,
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                  itemCount: messages.length + (c.chatBusy ? 1 : 0),
                  itemBuilder: (context, index) {
                    if (index == messages.length) {
                      return const Padding(
                        padding: EdgeInsets.symmetric(vertical: 8),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                            SizedBox(width: 9),
                            Text(
                              'AI sedang mengetik...',
                              style: TextStyle(
                                  color: AppColors.muted, fontSize: 11),
                            ),
                          ],
                        ),
                      );
                    }
                    final msg = messages[index];
                    final isUser = msg.role == 'user';
                    return SoftEntrance(
                      key: ValueKey('msg_${index}_${msg.createdAt}'),
                      duration: const Duration(milliseconds: 240),
                      offsetY: 8,
                      child: Align(
                        alignment: isUser
                            ? Alignment.centerRight
                            : Alignment.centerLeft,
                        child: Container(
                        constraints: BoxConstraints(
                          maxWidth: MediaQuery.sizeOf(context).width * 0.86,
                        ),
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.fromLTRB(13, 11, 13, 9),
                        decoration: BoxDecoration(
                          color: isUser
                              ? AppColors.indigo
                              : (dark ? AppColors.surface : Colors.white),
                          borderRadius: BorderRadius.circular(16),
                          border: isUser
                              ? null
                              : Border.all(
                                  color: dark
                                      ? AppColors.line
                                      : AppColors.lightBorder,
                                ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (msg.attachments.isNotEmpty) ...[
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: msg.attachments.map((att) {
                                  return Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8, vertical: 5),
                                    decoration: BoxDecoration(
                                      color: isUser
                                          ? Colors.white.withValues(alpha: 0.16)
                                          : AppColors.indigo
                                              .withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          att.isImage
                                              ? Icons.image_outlined
                                              : Icons
                                                  .insert_drive_file_outlined,
                                          size: 13,
                                          color: isUser
                                              ? Colors.white
                                              : AppColors.indigo,
                                        ),
                                        const SizedBox(width: 5),
                                        ConstrainedBox(
                                          constraints: const BoxConstraints(
                                              maxWidth: 160),
                                          child: Text(
                                            att.name,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w600,
                                              color: isUser
                                                  ? Colors.white
                                                  : null,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  );
                                }).toList(),
                              ),
                              const SizedBox(height: 8),
                            ],
                            MarkdownLiteText(
                              text: msg.text,
                              textColor: isUser ? Colors.white : null,
                              fontSize: 13.5,
                              lineHeight: 1.62,
                            ),
                            const SizedBox(height: 5),
                            Align(
                              alignment: Alignment.centerRight,
                              child: InkWell(
                                onTap: () {
                                  Clipboard.setData(
                                      ClipboardData(text: msg.text));
                                  _showSnack('Pesan disalin!');
                                },
                                child: Icon(
                                  Icons.copy_rounded,
                                  size: 13,
                                  color: isUser
                                      ? Colors.white70
                                      : AppColors.muted,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                  },
                ),
        ),
        if (_showQuickPrompts)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 6),
            child: Row(
              children: [
                _SuggestionChip(
                  label: 'Prioritaskan tugas',
                  onTap: () => _send(
                      'Bantu prioritaskan tugas aktifku hari ini secara ringkas.'),
                ),
                const SizedBox(width: 6),
                _SuggestionChip(
                  label: 'Rangkum konsep OOP',
                  onTap: () =>
                      _send('Rangkum 4 pilar OOP dengan analogi sederhana.'),
                ),
                const SizedBox(width: 6),
                _SuggestionChip(
                  label: 'Ide proyek Flutter',
                  onTap: () =>
                      _send('Berikan 3 ide proyek latihan Flutter tingkat pemula.'),
                ),
              ],
            ),
          ),
        if (_isListening)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.fromLTRB(14, 0, 14, 6),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: AppColors.rose.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: AppColors.rose.withValues(alpha: 0.35),
              ),
            ),
            child: const Row(
              children: [
                PulseGlow(
                  active: true,
                  minScale: 0.9,
                  maxScale: 1.15,
                  minOpacity: 0.65,
                  duration: Duration(milliseconds: 700),
                  child: Icon(Icons.graphic_eq_rounded,
                      size: 16, color: AppColors.rose),
                ),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Mendengarkan... Bicara sekarang, ketuk mikrofon untuk berhenti.',
                    style: TextStyle(
                      fontSize: 10.5,
                      color: AppColors.rose,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        if (_pending.isNotEmpty)
          SizedBox(
            height: 62,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 6),
              itemCount: _pending.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final item = _pending[index];
                return Container(
                  padding: const EdgeInsets.fromLTRB(8, 6, 4, 6),
                  decoration: BoxDecoration(
                    color: dark ? AppColors.surface : Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: dark ? AppColors.line : AppColors.lightBorder,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (item.previewBytes != null)
                        ClipRRect(
                          borderRadius: BorderRadius.circular(7),
                          child: Image.memory(
                            item.previewBytes!,
                            width: 36,
                            height: 36,
                            fit: BoxFit.cover,
                          ),
                        )
                      else
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: AppColors.indigo.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(7),
                          ),
                          child: const Icon(
                            Icons.insert_drive_file_outlined,
                            size: 18,
                            color: AppColors.indigo,
                          ),
                        ),
                      const SizedBox(width: 8),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 120),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item.attachment.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              _formatBytes(item.attachment.size),
                              style: const TextStyle(
                                color: AppColors.muted,
                                fontSize: 9.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        iconSize: 16,
                        onPressed: () =>
                            setState(() => _pending.removeAt(index)),
                        icon: const Icon(Icons.close_rounded,
                            color: AppColors.muted),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        Container(
          padding: const EdgeInsets.fromLTRB(10, 8, 12, 12),
          decoration: BoxDecoration(
            border: Border(
              top: BorderSide(
                color: dark ? AppColors.line : AppColors.lightBorder,
              ),
            ),
          ),
          child: Row(
            children: [
              IconButton(
                onPressed: c.chatBusy ? null : _showAttachMenu,
                tooltip: 'Lampirkan file atau gambar',
                visualDensity: VisualDensity.compact,
                icon: Icon(
                  Icons.attach_file_rounded,
                  size: 20,
                  color: _pending.isNotEmpty
                      ? AppColors.indigo
                      : AppColors.muted,
                ),
              ),
              IconButton(
                onPressed: c.chatBusy ? null : _toggleMic,
                tooltip: _isListening ? 'Hentikan mikrofon' : 'Input suara',
                visualDensity: VisualDensity.compact,
                icon: PulseGlow(
                  active: _isListening,
                  minScale: 0.94,
                  maxScale: 1.14,
                  minOpacity: 0.78,
                  duration: const Duration(milliseconds: 700),
                  child: Icon(
                    _isListening
                        ? Icons.stop_circle_rounded
                        : Icons.mic_none_rounded,
                    size: 21,
                    color: _isListening ? AppColors.rose : AppColors.muted,
                  ),
                ),
              ),
              const SizedBox(width: 2),
              Expanded(
                child: TextField(
                  controller: _inputCtrl,
                  minLines: 1,
                  maxLines: 4,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _send(),
                  decoration: InputDecoration(
                    hintText: _isListening
                        ? 'Mendengarkan suaramu...'
                        : 'Tulis pertanyaan belajarmu...',
                    hintStyle:
                        const TextStyle(color: AppColors.muted, fontSize: 12),
                    fillColor: Theme.of(context).cardColor,
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 11),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              MagneticButton(
                borderRadius: 24,
                child: IconButton.filled(
                  onPressed: c.chatBusy ? null : _send,
                  style: IconButton.styleFrom(
                    backgroundColor: AppColors.indigo,
                    foregroundColor: Colors.white,
                  ),
                  icon: const Icon(Icons.send_rounded, size: 19),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SuggestionChip extends StatelessWidget {
  const _SuggestionChip({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ActionChip(
      label: Text(label, style: const TextStyle(fontSize: 10.5)),
      onPressed: onTap,
    );
  }
}

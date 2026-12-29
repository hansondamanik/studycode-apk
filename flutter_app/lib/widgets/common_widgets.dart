import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_math_fork/flutter_math.dart';

import '../theme/app_theme.dart';
import 'motion.dart';

class AppCard extends StatelessWidget {
  const AppCard({
    required this.child,
    this.padding = EdgeInsets.zero,
    this.onTap,
    this.borderColor,
    super.key,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final card = Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: dark ? AppColors.surface : Colors.white,
        borderRadius: BorderRadius.circular(19),
        border: Border.all(
          color: borderColor ??
              (dark
                  ? AppColors.line.withValues(alpha: 0.78)
                  : AppColors.lightBorder),
        ),
        boxShadow: dark
            ? null
            : [
                BoxShadow(
                  color: const Color(0xFF37466C).withValues(alpha: 0.05),
                  blurRadius: 18,
                  offset: const Offset(0, 7),
                ),
              ],
      ),
      child: child,
    );
    if (onTap == null) return card;
    return PressScale(
      child: SpotlightTiltCard(
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(19),
          clipBehavior: Clip.antiAlias,
          child: InkWell(onTap: onTap, child: card),
        ),
      ),
    );
  }
}

class TinyTag extends StatelessWidget {
  const TinyTag({
    required this.label,
    required this.color,
    this.icon,
    super.key,
  });

  final String label;
  final Color color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 10, color: color),
            const SizedBox(width: 3),
          ],
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 9,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class SectionHeading extends StatelessWidget {
  const SectionHeading({
    required this.title,
    this.trailing,
    this.onTap,
    super.key,
  });

  final String title;
  final String? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: Theme.of(context)
                .textTheme
                .titleSmall
                ?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.2),
          ),
        ),
        if (trailing != null && onTap != null)
          InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 4),
              child: Text(
                '$trailing  ›',
                style: const TextStyle(
                  color: AppColors.indigo,
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class EmptyStateView extends StatelessWidget {
  const EmptyStateView({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.color = AppColors.mint,
    super.key,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 60,
              height: 60,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.13),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: color, size: 28),
            ),
            const SizedBox(height: 12),
            Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(height: 5),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.muted, fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }
}

/// Strips raw Markdown markers for compact plain-text previews in list cards.
String stripMarkdownPlain(String raw) {
  return raw
      .replaceAll(RegExp(r'```[\s\S]*?```'), ' [kode] ')
      .replaceAll(RegExp(r'^#{1,6}\s+', multiLine: true), '')
      .replaceAll(RegExp(r'^>\s?', multiLine: true), '')
      .replaceAll(RegExp(r'^[-*+]\s+', multiLine: true), '• ')
      .replaceAllMapped(RegExp(r'\*\*\*([^*]+)\*\*\*'), (m) => m.group(1) ?? '')
      .replaceAllMapped(RegExp(r'\*\*([^*]+)\*\*'), (m) => m.group(1) ?? '')
      .replaceAllMapped(RegExp(r'\*([^*]+)\*'), (m) => m.group(1) ?? '')
      .replaceAllMapped(RegExp(r'`([^`]+)`'), (m) => m.group(1) ?? '')
      .replaceAll(RegExp(r'\n{2,}'), '\n')
      .trim();
}

({String tex, int nextLine})? _readDisplayMath(List<String> lines, int start) {
  final firstLine = lines[start].trim();
  final delimiter = firstLine.startsWith(r'$$')
      ? r'$$'
      : firstLine.startsWith(r'\[')
          ? r'\['
          : null;
  if (delimiter == null) return null;

  final closingDelimiter = delimiter == r'$$' ? r'$$' : r'\]';
  final expression = StringBuffer();
  var lineIndex = start;
  var current = firstLine.substring(delimiter.length);

  while (true) {
    final closingIndex = current.indexOf(closingDelimiter);
    if (closingIndex >= 0) {
      if (current
          .substring(closingIndex + closingDelimiter.length)
          .trim()
          .isNotEmpty) {
        return null;
      }
      expression.write(current.substring(0, closingIndex));
      return (tex: expression.toString().trim(), nextLine: lineIndex + 1);
    }

    expression.write(current);
    lineIndex++;
    if (lineIndex >= lines.length) return null;
    expression.write('\n');
    current = lines[lineIndex].trim();
  }
}

List<String>? _splitMarkdownTableRow(String line) {
  final trimmed = line.trim();
  if (!trimmed.contains('|')) return null;
  final content =
      trimmed.replaceFirst(RegExp(r'^\|'), '').replaceFirst(RegExp(r'\|$'), '');
  return content.split('|').map((cell) => cell.trim()).toList();
}

bool _isMarkdownTableStart(List<String> lines, int index) {
  if (index + 1 >= lines.length) return false;
  final header = _splitMarkdownTableRow(lines[index]);
  final separator = _splitMarkdownTableRow(lines[index + 1]);
  if (header == null ||
      separator == null ||
      header.length != separator.length) {
    return false;
  }
  return separator.every((cell) => RegExp(r'^:?-{3,}:?$').hasMatch(cell));
}

/// Renders Markdown matching StudyCode web app's `.md-content` typography:
/// headings (with indigo h3), bold/italic inline spans, bullet & numbered lists,
/// tables, tinted blockquote callout boxes, TeX math, horizontal rules, inline
/// code, and code blocks.
class MarkdownLiteText extends StatelessWidget {
  const MarkdownLiteText({
    required this.text,
    this.textColor,
    this.fontSize = 14.5,
    this.lineHeight = 1.68,
    super.key,
  });

  final String text;
  final Color? textColor;
  final double fontSize;
  final double lineHeight;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final defaultBody = textColor ??
        (dark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight);
    final strongColor = textColor ??
        (dark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight);
    final accentColor = textColor ??
        (dark ? AppColors.accentTextDark : AppColors.accentTextLight);
    final borderAccent = dark ? AppColors.indigo : AppColors.indigoDark;
    final quoteBg = textColor != null
        ? Colors.white.withValues(alpha: 0.12)
        : (dark
            ? AppColors.indigo.withValues(alpha: 0.16)
            : const Color(0xFFEEF2FF));
    final inlineCodeBg = textColor != null
        ? Colors.white.withValues(alpha: 0.18)
        : (dark
            ? AppColors.indigo.withValues(alpha: 0.15)
            : const Color(0xFFEEF2FF));
    final inlineCodeFg = textColor ??
        (dark ? const Color(0xFFC7D2FE) : AppColors.accentTextLight);
    final inlineCodeBorder = textColor != null
        ? Colors.white.withValues(alpha: 0.25)
        : (dark
            ? const Color(0xFF818CF8).withValues(alpha: 0.24)
            : const Color(0xFFC7D2FE));

    final blocks = <Widget>[];
    final lines = text.replaceAll('\r\n', '\n').split('\n');
    var i = 0;

    while (i < lines.length) {
      final line = lines[i];
      final trimmed = line.trim();

      if (trimmed.isEmpty) {
        i++;
        continue;
      }

      // Fenced code block ```lang ... ```
      if (trimmed.startsWith('```')) {
        final lang = trimmed.substring(3).trim();
        final codeLines = <String>[];
        i++;
        while (i < lines.length && !lines[i].trim().startsWith('```')) {
          codeLines.add(lines[i]);
          i++;
        }
        if (i < lines.length) i++;
        blocks.add(
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: _CodeBlock(lang: lang, code: codeLines.join('\n')),
          ),
        );
        continue;
      }

      final displayMath = _readDisplayMath(lines, i);
      if (displayMath != null) {
        blocks.add(
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Math.tex(
                displayMath.tex,
                mathStyle: MathStyle.display,
                textStyle: TextStyle(fontSize: fontSize, color: defaultBody),
                onErrorFallback: (error) => Text(
                  displayMath.tex,
                  style: TextStyle(fontSize: fontSize, color: defaultBody),
                ),
              ),
            ),
          ),
        );
        i = displayMath.nextLine;
        continue;
      }

      if (_isMarkdownTableStart(lines, i)) {
        final header = _splitMarkdownTableRow(lines[i])!;
        final tableRows = <List<String>>[header];
        i += 2;
        while (i < lines.length) {
          final row = _splitMarkdownTableRow(lines[i]);
          if (row == null) break;
          tableRows.add(row);
          i++;
        }
        final columnCount = header.length;
        blocks.add(
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final rows = <TableRow>[];
                for (var rowIndex = 0;
                    rowIndex < tableRows.length;
                    rowIndex++) {
                  final isHeader = rowIndex == 0;
                  final row = tableRows[rowIndex];
                  rows.add(
                    TableRow(
                      decoration: BoxDecoration(
                        color: isHeader
                            ? (dark ? AppColors.surfaceRaised : Colors.white)
                            : rowIndex.isEven
                                ? (dark
                                    ? AppColors.surface
                                    : const Color(0xFFF1F5F9))
                                : Colors.transparent,
                      ),
                      children: List.generate(columnCount, (columnIndex) {
                        final cell =
                            columnIndex < row.length ? row[columnIndex] : '';
                        final cellColor = isHeader ? strongColor : defaultBody;
                        return Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                          child: SelectableText.rich(
                            TextSpan(
                              style: TextStyle(
                                fontSize: fontSize,
                                height: lineHeight,
                                color: cellColor,
                                fontWeight: isHeader
                                    ? FontWeight.w700
                                    : FontWeight.w400,
                              ),
                              children: _parseInline(
                                cell,
                                baseColor: cellColor,
                                strongColor: strongColor,
                                inlineCodeBg: inlineCodeBg,
                                inlineCodeFg: inlineCodeFg,
                                inlineCodeBorder: inlineCodeBorder,
                                fontSize: fontSize,
                              ),
                            ),
                          ),
                        );
                      }),
                    ),
                  );
                }
                return SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minWidth: constraints.maxWidth.isFinite
                          ? constraints.maxWidth
                          : 0,
                    ),
                    child: Table(
                      defaultColumnWidth: const IntrinsicColumnWidth(flex: 1),
                      border: TableBorder.all(
                        color: dark ? AppColors.line : AppColors.lightBorder,
                      ),
                      children: rows,
                    ),
                  ),
                );
              },
            ),
          ),
        );
        continue;
      }

      // Horizontal rule
      if (RegExp(r'^(-{3,}|\*{3,}|_{3,})$').hasMatch(trimmed)) {
        blocks.add(
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Divider(
              height: 1,
              color: dark ? AppColors.line : AppColors.lightBorder,
            ),
          ),
        );
        i++;
        continue;
      }

      // Headings (#, ##, ###)
      final headingMatch = RegExp(r'^(#{1,6})\s+(.+)$').firstMatch(trimmed);
      if (headingMatch != null) {
        final level = headingMatch.group(1)!.length;
        final content = headingMatch.group(2)!.trim();
        final double hSize = switch (level) {
          1 => fontSize * 1.36,
          2 => fontSize * 1.18,
          _ => fontSize * 1.06,
        };
        final hColor = level >= 3 ? accentColor : strongColor;
        final hWeight = level == 1 ? FontWeight.w800 : FontWeight.w700;
        blocks.add(
          Padding(
            padding: EdgeInsets.only(
              top: blocks.isEmpty ? 0 : (level == 1 ? 14 : 11),
              bottom: 6,
            ),
            child: SelectableText.rich(
              TextSpan(
                style: TextStyle(
                  fontSize: hSize,
                  height: 1.38,
                  fontWeight: hWeight,
                  letterSpacing: level <= 2 ? -0.3 : -0.1,
                  color: hColor,
                ),
                children: _parseInline(
                  content,
                  baseColor: hColor,
                  strongColor: hColor,
                  inlineCodeBg: inlineCodeBg,
                  inlineCodeFg: inlineCodeFg,
                  inlineCodeBorder: inlineCodeBorder,
                  fontSize: hSize,
                ),
              ),
            ),
          ),
        );
        i++;
        continue;
      }

      // Blockquote callout (> ...) — group consecutive lines
      if (trimmed.startsWith('>')) {
        final quoteLines = <String>[];
        while (i < lines.length && lines[i].trim().startsWith('>')) {
          quoteLines.add(
            lines[i].trim().replaceFirst(RegExp(r'^>\s?'), ''),
          );
          i++;
        }
        blocks.add(
          Container(
            width: double.infinity,
            margin: const EdgeInsets.symmetric(vertical: 8),
            padding: const EdgeInsets.fromLTRB(14, 11, 14, 11),
            decoration: BoxDecoration(
              color: quoteBg,
              borderRadius: const BorderRadius.only(
                topRight: Radius.circular(10),
                bottomRight: Radius.circular(10),
              ),
              border: Border(
                left: BorderSide(color: borderAccent, width: 3.2),
              ),
            ),
            child: MarkdownLiteText(
              text: quoteLines.join('\n'),
              textColor: textColor,
              fontSize: fontSize,
              lineHeight: lineHeight,
            ),
          ),
        );
        continue;
      }

      // Unordered bullet list (- , * , • )
      final bulletMatch = RegExp(r'^(\s*)([-*•])\s+(.+)$').firstMatch(line);
      if (bulletMatch != null) {
        final indent = (bulletMatch.group(1)?.length ?? 0) * 6.0;
        final content = bulletMatch.group(3)!.trim();
        blocks.add(
          Padding(
            padding: EdgeInsets.only(left: 6 + indent, top: 3, bottom: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: EdgeInsets.only(top: fontSize * 0.6, right: 9),
                  child: Container(
                    width: 5,
                    height: 5,
                    decoration: BoxDecoration(
                      color: strongColor.withValues(alpha: 0.8),
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
                Expanded(
                  child: SelectableText.rich(
                    TextSpan(
                      style: TextStyle(
                        fontSize: fontSize,
                        height: lineHeight,
                        color: defaultBody,
                      ),
                      children: _parseInline(
                        content,
                        baseColor: defaultBody,
                        strongColor: strongColor,
                        inlineCodeBg: inlineCodeBg,
                        inlineCodeFg: inlineCodeFg,
                        inlineCodeBorder: inlineCodeBorder,
                        fontSize: fontSize,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
        i++;
        continue;
      }

      // Ordered list (1. ...)
      final ordMatch = RegExp(r'^(\s*)(\d+)\.\s+(.+)$').firstMatch(line);
      if (ordMatch != null) {
        final indent = (ordMatch.group(1)?.length ?? 0) * 6.0;
        final number = ordMatch.group(2)!;
        final content = ordMatch.group(3)!.trim();
        // If line looks like a standalone section header (e.g. "1. Artefak Utama: ..."), style as accent heading when short and boldable? Keep normal crisp ordered list matching CSS.
        blocks.add(
          Padding(
            padding: EdgeInsets.only(left: 2 + indent, top: 3, bottom: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 22,
                  child: Text(
                    '$number.',
                    style: TextStyle(
                      fontSize: fontSize,
                      height: lineHeight,
                      fontWeight: FontWeight.w700,
                      color: strongColor,
                    ),
                  ),
                ),
                Expanded(
                  child: SelectableText.rich(
                    TextSpan(
                      style: TextStyle(
                        fontSize: fontSize,
                        height: lineHeight,
                        color: defaultBody,
                      ),
                      children: _parseInline(
                        content,
                        baseColor: defaultBody,
                        strongColor: strongColor,
                        inlineCodeBg: inlineCodeBg,
                        inlineCodeFg: inlineCodeFg,
                        inlineCodeBorder: inlineCodeBorder,
                        fontSize: fontSize,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
        i++;
        continue;
      }

      // Regular paragraph (group contiguous plain lines)
      final paraLines = <String>[trimmed];
      i++;
      while (i < lines.length) {
        final next = lines[i];
        final nextTrim = next.trim();
        if (nextTrim.isEmpty ||
            nextTrim.startsWith('#') ||
            nextTrim.startsWith('>') ||
            nextTrim.startsWith('```') ||
            _readDisplayMath(lines, i) != null ||
            _isMarkdownTableStart(lines, i) ||
            RegExp(r'^(\s*)([-*•])\s+').hasMatch(next) ||
            RegExp(r'^(\s*)(\d+)\.\s+').hasMatch(next) ||
            RegExp(r'^(-{3,}|\*{3,}|_{3,})$').hasMatch(nextTrim)) {
          break;
        }
        paraLines.add(nextTrim);
        i++;
      }

      blocks.add(
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: SelectableText.rich(
            TextSpan(
              style: TextStyle(
                fontSize: fontSize,
                height: lineHeight,
                color: defaultBody,
              ),
              children: _parseInline(
                paraLines.join('\n'),
                baseColor: defaultBody,
                strongColor: strongColor,
                inlineCodeBg: inlineCodeBg,
                inlineCodeFg: inlineCodeFg,
                inlineCodeBorder: inlineCodeBorder,
                fontSize: fontSize,
              ),
            ),
          ),
        ),
      );
    }

    if (blocks.isEmpty) {
      return SelectableText(
        text,
        style: TextStyle(
          color: defaultBody,
          fontSize: fontSize,
          height: lineHeight,
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: blocks,
    );
  }

  List<InlineSpan> _parseInline(
    String input, {
    required Color baseColor,
    required Color strongColor,
    required Color inlineCodeBg,
    required Color inlineCodeFg,
    required Color inlineCodeBorder,
    required double fontSize,
  }) {
    final spans = <InlineSpan>[];
    final pattern = RegExp(
      r'`([^`]+)`|\$\$([\s\S]+?)\$\$|\\\[([\s\S]+?)\\\]|\$([^$\n]+)\$|\\\(([\s\S]+?)\\\)|\*\*\*([^*]+)\*\*\*|\*\*([^*]+)\*\*|\*([^*\n]+)\*|_([^_\n]+)_',
    );
    var last = 0;
    for (final m in pattern.allMatches(input)) {
      if (m.start > last) {
        spans.add(TextSpan(text: input.substring(last, m.start)));
      }
      if (m.group(1) != null) {
        spans.add(
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              margin: const EdgeInsets.symmetric(horizontal: 1),
              decoration: BoxDecoration(
                color: inlineCodeBg,
                borderRadius: BorderRadius.circular(5),
                border: Border.all(color: inlineCodeBorder),
              ),
              child: Text(
                m.group(1)!,
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: fontSize * 0.84,
                  color: inlineCodeFg,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        );
      } else if (m.group(2) != null ||
          m.group(3) != null ||
          m.group(4) != null ||
          m.group(5) != null) {
        final tex = m.group(2) ?? m.group(3) ?? m.group(4) ?? m.group(5)!;
        spans.add(
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: Math.tex(
              tex,
              mathStyle: MathStyle.text,
              textStyle: TextStyle(fontSize: fontSize, color: baseColor),
              onErrorFallback: (error) => Text(
                tex,
                style: TextStyle(fontSize: fontSize, color: baseColor),
              ),
            ),
          ),
        );
      } else if (m.group(6) != null) {
        spans.add(
          TextSpan(
            text: m.group(6),
            style: TextStyle(
              color: strongColor,
              fontWeight: FontWeight.w700,
              fontStyle: FontStyle.italic,
            ),
          ),
        );
      } else if (m.group(7) != null) {
        spans.add(
          TextSpan(
            text: m.group(7),
            style: TextStyle(
              color: strongColor,
              fontWeight: FontWeight.w700,
            ),
          ),
        );
      } else if (m.group(8) != null || m.group(9) != null) {
        spans.add(
          TextSpan(
            text: m.group(8) ?? m.group(9),
            style: TextStyle(
              color: baseColor,
              fontStyle: FontStyle.italic,
            ),
          ),
        );
      }
      last = m.end;
    }
    if (last < input.length) {
      spans.add(TextSpan(text: input.substring(last)));
    }
    return spans;
  }
}

class _CodeBlock extends StatelessWidget {
  const _CodeBlock({required this.lang, required this.code});

  final String lang;
  final String code;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: const Color(0xFF070B14),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: const Color(0xFF94A3B8).withValues(alpha: 0.2),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(12, 6, 8, 6),
            decoration: const BoxDecoration(
              color: Color(0xFF0F172A),
              borderRadius: BorderRadius.vertical(top: Radius.circular(11)),
            ),
            child: Row(
              children: [
                Text(
                  lang.isEmpty ? 'kode' : lang,
                  style: const TextStyle(
                    color: Color(0xFF94A3B8),
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const Spacer(),
                InkWell(
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: code));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Kode disalin!')),
                    );
                  },
                  borderRadius: BorderRadius.circular(6),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: const Color(0xFF94A3B8).withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: const Color(0xFF94A3B8).withValues(alpha: 0.24),
                      ),
                    ),
                    child: const Text(
                      'Salin',
                      style: TextStyle(
                        color: Color(0xFFE2E8F0),
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.all(13),
            child: SelectableText(
              code,
              style: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 12.5,
                height: 1.58,
                color: Color(0xFFE2E8F0),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

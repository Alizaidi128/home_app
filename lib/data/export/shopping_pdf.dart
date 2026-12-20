import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

/// One thing to buy: what, and how much. No prices on purpose.
class ShoppingEntry {
  const ShoppingEntry(this.name, this.quantity, {this.bought = false});
  final String name;

  /// "2 kg", "1.5 L", or just "3".
  final String quantity;
  final bool bought;
}

/// A group of the list, such as Vegetables.
class ShoppingSection {
  const ShoppingSection(this.title, this.entries);
  final String title;
  final List<ShoppingEntry> entries;
}

/// Everything the shopping list shows, on screen and in the PDF.
class ShoppingDoc {
  const ShoppingDoc({
    required this.title,
    required this.subtitle,
    required this.sections,
  });
  final String title;
  final String subtitle;
  final List<ShoppingSection> sections;

  int get count => sections.fold(0, (a, s) => a + s.entries.length);
}

const _teal = PdfColor.fromInt(0xFF0E6B5E);
const _tealSoft = PdfColor.fromInt(0xFFE3F0ED);
const _ink = PdfColor.fromInt(0xFF1B2421);
const _muted = PdfColor.fromInt(0xFF6A7773);

/// Draws the list as an A4 checklist: a group heading, then one row per item
/// with an empty box to tick in the shop and the quantity on the right.
///
/// [fallbackFont] (TrueType bytes) covers names with letters the built-in
/// fonts lack; the page itself uses the standard fonts.
Future<Uint8List> buildShoppingPdf(
  ShoppingDoc doc, {
  ByteData? fallbackFont,
}) async {
  final fallback = fallbackFont == null ? null : pw.Font.ttf(fallbackFont);
  final theme = pw.ThemeData.withFont(
    base: pw.Font.helvetica(),
    bold: pw.Font.helveticaBold(),
    fontFallback: [?fallback],
  );
  final pdf = pw.Document(title: doc.title, author: 'Home');

  pw.Widget group(ShoppingSection s) => pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.stretch,
    children: [
      pw.Container(
        margin: const pw.EdgeInsets.only(top: 10, bottom: 3),
        padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: pw.BoxDecoration(
          color: _tealSoft,
          borderRadius: pw.BorderRadius.circular(5),
        ),
        child: pw.Text(
          s.title,
          style: pw.TextStyle(
            fontWeight: pw.FontWeight.bold,
            fontSize: 12,
            color: _teal,
          ),
        ),
      ),
      for (final e in s.entries)
        pw.Container(
          padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: const pw.BoxDecoration(
            border: pw.Border(
              bottom: pw.BorderSide(color: PdfColors.grey300, width: 0.5),
            ),
          ),
          child: pw.Row(
            children: [
              pw.Container(
                width: 11,
                height: 11,
                margin: const pw.EdgeInsets.only(right: 10),
                decoration: pw.BoxDecoration(
                  border: pw.Border.all(color: _muted, width: 1),
                  borderRadius: pw.BorderRadius.circular(2.5),
                  color: e.bought ? _tealSoft : null,
                ),
                child: e.bought
                    ? pw.Center(
                        child: pw.Container(
                          width: 5,
                          height: 5,
                          decoration: const pw.BoxDecoration(
                            color: _teal,
                            shape: pw.BoxShape.circle,
                          ),
                        ),
                      )
                    : null,
              ),
              pw.Expanded(
                child: pw.Text(
                  e.name,
                  style: pw.TextStyle(
                    fontSize: 12,
                    color: e.bought ? _muted : _ink,
                    decoration: e.bought ? pw.TextDecoration.lineThrough : null,
                  ),
                ),
              ),
              pw.Text(
                e.quantity,
                style: pw.TextStyle(
                  fontSize: 12,
                  fontWeight: pw.FontWeight.bold,
                  color: e.bought ? _muted : _ink,
                ),
              ),
            ],
          ),
        ),
    ],
  );

  pdf.addPage(
    pw.MultiPage(
      pageTheme: pw.PageTheme(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(40, 40, 40, 44),
        theme: theme,
      ),
      header: (ctx) => ctx.pageNumber == 1
          ? pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  doc.title,
                  style: pw.TextStyle(
                    fontSize: 26,
                    fontWeight: pw.FontWeight.bold,
                    color: _teal,
                  ),
                ),
                pw.SizedBox(height: 3),
                pw.Text(
                  '${doc.subtitle}  |  ${doc.count} '
                  '${doc.count == 1 ? 'item' : 'items'}',
                  style: const pw.TextStyle(fontSize: 11, color: _muted),
                ),
                pw.SizedBox(height: 6),
                pw.Divider(color: _teal, thickness: 1.2),
              ],
            )
          : pw.Container(
              margin: const pw.EdgeInsets.only(bottom: 6),
              child: pw.Text(
                '${doc.title}, ${doc.subtitle}',
                style: const pw.TextStyle(fontSize: 9, color: _muted),
              ),
            ),
      footer: (ctx) => pw.Align(
        alignment: pw.Alignment.centerRight,
        child: pw.Text(
          'Page ${ctx.pageNumber} of ${ctx.pagesCount}',
          style: const pw.TextStyle(fontSize: 9, color: _muted),
        ),
      ),
      build: (_) => [for (final s in doc.sections) group(s)],
    ),
  );
  return pdf.save();
}

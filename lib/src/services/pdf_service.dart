import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../core/l10n.dart';
import '../core/money.dart';
import '../core/table_code.dart';
import '../domain/menu.dart';
import '../domain/restaurant.dart';

/// Builds printable documents: a menu to take away and QR cards for tables.
abstract final class PdfService {
  static const _muted = PdfColor.fromInt(0xFF52685F);

  static Future<void> shareMenu(
    Menu menu,
    AppLocalizations l10n,
    String language,
  ) async => Printing.sharePdf(
    bytes: await buildMenu(menu, l10n, language),
    filename: '${menu.restaurant.slug}.pdf',
  );

  static Future<void> printTables(
    Restaurant restaurant,
    List<DiningTable> tables,
    String baseUrl,
  ) => Printing.layoutPdf(
    name: '${restaurant.slug}-tables',
    onLayout: (_) => buildTables(restaurant, tables, baseUrl),
  );

  static Future<Uint8List> buildMenu(
    Menu menu,
    AppLocalizations l10n,
    String language,
  ) async {
    final restaurant = menu.restaurant;
    final document = pw.Document(theme: await _theme());
    document.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(48),
        build: (_) => [
          pw.Text(restaurant.name, style: _bold(28)),
          for (final line in [
            restaurant.description,
            restaurant.address,
            restaurant.phone,
          ])
            if (line.isNotEmpty) pw.Text(line),
          for (final category in menu.categories)
            if (category.dishes.isNotEmpty) ...[
              pw.SizedBox(height: 20),
              pw.Text(category.nameIn(language), style: _bold(18)),
              for (final dish in category.dishes)
                pw.Padding(
                  padding: const pw.EdgeInsets.only(top: 8),
                  child: pw.Row(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Expanded(
                        child: pw.Column(
                          crossAxisAlignment: pw.CrossAxisAlignment.start,
                          children: [
                            pw.Text(dish.nameIn(language), style: _bold(12)),
                            if (dish.descriptionIn(language) case final text
                                when text.isNotEmpty)
                              pw.Text(text),
                            if (dish.dietary.isNotEmpty)
                              pw.Text(
                                dish.dietary.map(l10n.diet).join(', '),
                                style: const pw.TextStyle(color: _muted),
                              ),
                            if (dish.allergens.isNotEmpty)
                              pw.Text(
                                l10n.contains(
                                  dish.allergens.map(l10n.allergen).join(', '),
                                ),
                                style: const pw.TextStyle(color: _muted),
                              ),
                          ],
                        ),
                      ),
                      pw.SizedBox(width: 24),
                      pw.Text(
                        Money.format(
                          dish.priceMinor,
                          restaurant.currency,
                          locale: language,
                        ),
                        style: _bold(12),
                      ),
                    ],
                  ),
                ),
            ],
        ],
      ),
    );
    return document.save();
  }

  /// Six cards to a page, to be cut out and placed on tables.
  static Future<Uint8List> buildTables(
    Restaurant restaurant,
    List<DiningTable> tables,
    String baseUrl,
  ) async {
    const perPage = 6;
    final document = pw.Document(theme: await _theme());
    for (var start = 0; start < tables.length; start += perPage) {
      document.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(36),
          build: (_) => pw.GridView(
            crossAxisCount: 2,
            childAspectRatio: 0.95,
            children: [
              for (final table in tables.skip(start).take(perPage))
                pw.Container(
                  margin: const pw.EdgeInsets.all(6),
                  decoration: pw.BoxDecoration(
                    border: pw.Border.all(color: _muted, width: 0.5),
                  ),
                  child: pw.Column(
                    mainAxisAlignment: pw.MainAxisAlignment.center,
                    children: [
                      pw.Text(restaurant.name, style: _bold(14)),
                      pw.SizedBox(height: 8),
                      pw.BarcodeWidget(
                        barcode: pw.Barcode.qrCode(),
                        data: TableCode.link(baseUrl, table.qrToken),
                        width: 130,
                        height: 130,
                      ),
                      pw.SizedBox(height: 8),
                      pw.Text('Table ${table.label}', style: _bold(18)),
                      pw.Text('Scan to see the menu and order'),
                    ],
                  ),
                ),
            ],
          ),
        ),
      );
    }
    return document.save();
  }

  static pw.TextStyle _bold(double size) =>
      pw.TextStyle(fontSize: size, fontWeight: pw.FontWeight.bold);

  static Future<pw.ThemeData> _theme() async {
    Future<pw.Font> font(String name) async =>
        pw.Font.ttf(await rootBundle.load('assets/fonts/$name.ttf'));
    return pw.ThemeData.withFont(
      base: await font('Barlow-Regular'),
      bold: await font('Barlow-SemiBold'),
    );
  }
}

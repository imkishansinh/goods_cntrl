import 'dart:convert';
import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

import '../../../domain/models/reward.dart';

abstract final class RewardQrExporter {
  static Future<void> exportLotPdf({
    required RewardQrLot lot,
    required List<RewardQrCode> codes,
    required String businessName,
  }) async {
    final activeCodes = codes
        .where((c) => c.status == RewardQrStatus.active && !c.isClaimed)
        .toList();
    final targetCodes = activeCodes.isNotEmpty ? activeCodes : codes;
    if (targetCodes.isEmpty) {
      throw StateError('No QR codes available in this lot to export.');
    }

    final doc = pw.Document(title: '${lot.lotCode} Reward QR Stickers');
    final expiryStr = lot.expiresAt != null
        ? 'Exp: ${DateFormat('dd MMM yyyy').format(lot.expiresAt!.toLocal())}'
        : 'No Expiry';

    const perPage = 15; // 3 columns x 5 rows on A4
    for (var i = 0; i < targetCodes.length; i += perPage) {
      final chunk = targetCodes.skip(i).take(perPage).toList();
      doc.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(18),
          build: (context) {
            return pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Expanded(
                      child: pw.Text(
                        '$businessName — ${lot.formattedProductDisplayName}',
                        maxLines: 1,
                        style: pw.TextStyle(
                          fontSize: 10,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                    ),
                    pw.Text(
                      '${lot.lotCode} • ${lot.points} pts • $expiryStr',
                      style: const pw.TextStyle(fontSize: 9),
                    ),
                  ],
                ),
                pw.SizedBox(height: 10),
                pw.Expanded(
                  child: pw.GridView(
                    crossAxisCount: 3,
                    crossAxisSpacing: 10,
                    mainAxisSpacing: 10,
                    childAspectRatio: 1.05,
                    children: [
                      for (final code in chunk)
                        pw.Container(
                          padding: const pw.EdgeInsets.all(8),
                          decoration: pw.BoxDecoration(
                            border: pw.Border.all(
                              color: PdfColors.grey400,
                              width: 0.75,
                            ),
                            borderRadius: pw.BorderRadius.circular(6),
                          ),
                          child: pw.Column(
                            mainAxisAlignment: pw.MainAxisAlignment.center,
                            children: [
                              pw.Text(
                                businessName,
                                maxLines: 1,
                                style: pw.TextStyle(
                                  fontSize: 7.5,
                                  fontWeight: pw.FontWeight.bold,
                                ),
                              ),
                              pw.SizedBox(height: 3),
                              pw.BarcodeWidget(
                                barcode: pw.Barcode.qrCode(),
                                data: code.qrUrl,
                                width: 76,
                                height: 76,
                              ),
                              pw.SizedBox(height: 4),
                              pw.Text(
                                '${lot.points} PTS',
                                style: pw.TextStyle(
                                  fontSize: 9,
                                  fontWeight: pw.FontWeight.bold,
                                ),
                              ),
                              pw.Text(
                                lot.formattedProductDisplayName,
                                maxLines: 1,
                                textAlign: pw.TextAlign.center,
                                style: const pw.TextStyle(fontSize: 6.5),
                              ),
                              pw.Text(
                                code.token,
                                maxLines: 1,
                                style: pw.TextStyle(
                                  fontSize: 5.8,
                                  fontWeight: pw.FontWeight.bold,
                                  color: PdfColors.grey800,
                                ),
                              ),
                              pw.Text(
                                lot.lotCode,
                                style: const pw.TextStyle(
                                  fontSize: 5.5,
                                  color: PdfColors.grey700,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      );
    }

    final bytes = await doc.save();
    await SharePlus.instance.share(
      ShareParams(
        files: [
          XFile.fromData(
            Uint8List.fromList(bytes),
            mimeType: 'application/pdf',
            name: '${lot.lotCode}_qr_stickers.pdf',
          ),
        ],
        subject: '${lot.lotCode} Reward QR Stickers (${targetCodes.length})',
      ),
    );
  }

  static Future<void> exportLotCsv({
    required RewardQrLot lot,
    required List<RewardQrCode> codes,
  }) async {
    if (codes.isEmpty) {
      throw StateError('No QR codes available in this lot to export.');
    }

    final buf = StringBuffer()
      ..writeln(
        'lot_code,token,qr_url,product_name,sku,points,expires_at,status,claimed_at',
      );
    final expiryIso = lot.expiresAt?.toUtc().toIso8601String() ?? '';
    for (final c in codes) {
      final status = c.isClaimed ? 'CLAIMED' : c.status.dbValue;
      final claimedAt = c.claimedAt?.toUtc().toIso8601String() ?? '';
      buf.writeln(
        '${_csvCell(lot.lotCode)},'
        '${_csvCell(c.token)},'
        '${_csvCell(c.qrUrl)},'
        '${_csvCell(lot.productName ?? '')},'
        '${_csvCell(lot.productSku ?? '')},'
        '${lot.points},'
        '${_csvCell(expiryIso)},'
        '${_csvCell(status)},'
        '${_csvCell(claimedAt)}',
      );
    }

    final bytes = Uint8List.fromList(utf8.encode(buf.toString()));
    await SharePlus.instance.share(
      ShareParams(
        files: [
          XFile.fromData(
            bytes,
            mimeType: 'text/csv',
            name: '${lot.lotCode}_qr_codes.csv',
          ),
        ],
        subject: '${lot.lotCode} Reward QR Codes CSV',
      ),
    );
  }

  static String _csvCell(String value) {
    final escaped = value.replaceAll('"', '""');
    return '"$escaped"';
  }
}

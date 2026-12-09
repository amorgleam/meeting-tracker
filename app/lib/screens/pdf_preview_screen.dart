import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:printing/printing.dart';
import '../theme/institutional_theme.dart';
import '../services/export_service.dart';

class PdfPreviewScreen extends StatefulWidget {
  final String title;
  final String filename;
  final Uint8List pdfBytes;

  const PdfPreviewScreen({
    super.key,
    required this.title,
    required this.filename,
    required this.pdfBytes,
  });

  @override
  State<PdfPreviewScreen> createState() => _PdfPreviewScreenState();
}

class _PdfPreviewScreenState extends State<PdfPreviewScreen> {
  bool _isDownloading = false;
  bool _isSharing = false;

  Future<void> _handleDownload() async {
    if (_isDownloading) return;
    setState(() => _isDownloading = true);
    try {
      final savedPath = await ExportService.downloadPdfBytes(
        filename: widget.filename,
        bytes: widget.pdfBytes,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('PDF downloaded: $savedPath'),
            backgroundColor: InstitutionalTheme.statusCompleted,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Download failed: $e'),
            backgroundColor: InstitutionalTheme.statusEliminated,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isDownloading = false);
    }
  }

  Future<void> _handleShare() async {
    if (_isSharing) return;
    setState(() => _isSharing = true);
    try {
      await Printing.sharePdf(
        bytes: widget.pdfBytes,
        filename: widget.filename,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Share unavailable on this browser, downloading instead... ($e)'),
            backgroundColor: InstitutionalTheme.primaryNavy,
          ),
        );
      }
      await _handleDownload();
    } finally {
      if (mounted) setState(() => _isSharing = false);
    }
  }

  Future<void> _handlePrint() async {
    try {
      await Printing.layoutPdf(
        onLayout: (_) async => widget.pdfBytes,
        name: widget.filename,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Print error: $e'),
            backgroundColor: InstitutionalTheme.statusEliminated,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: InstitutionalTheme.creamBackground,
      appBar: AppBar(
        title: Text(
          widget.title.toUpperCase(),
          style: const TextStyle(fontSize: 15, fontFamily: 'serif', fontWeight: FontWeight.w700),
        ),
        actions: [
          IconButton(
            tooltip: 'Print PDF',
            onPressed: _handlePrint,
            icon: Icon(Icons.print_outlined, color: InstitutionalTheme.goldLight),
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: Column(
        children: [
          // Action Strip: Download PDF & Share PDF (Mobile & Desktop Friendly)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: const BoxDecoration(
              color: InstitutionalTheme.creamSurface,
              border: Border(bottom: BorderSide(color: InstitutionalTheme.borderLedger, width: 1.5)),
            ),
            child: Wrap(
              spacing: 10,
              runSpacing: 8,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.picture_as_pdf, size: 18, color: InstitutionalTheme.primaryNavy),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        widget.filename,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: InstitutionalTheme.primaryNavy,
                        ),
                      ),
                    ),
                  ],
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: InstitutionalTheme.primaryNavy,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      ),
                      onPressed: _isDownloading ? null : _handleDownload,
                      icon: const Icon(Icons.download, size: 16),
                      label: Text(
                        _isDownloading ? 'SAVING...' : 'DOWNLOAD PDF',
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                      ),
                    ),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: InstitutionalTheme.goldDark,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      ),
                      onPressed: _isSharing ? null : _handleShare,
                      icon: const Icon(Icons.share, size: 16),
                      label: Text(
                        _isSharing ? 'OPENING...' : 'SHARE PDF',
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // Live Interactive Multi-Page PDF Preview
          Expanded(
            child: PdfPreview(
              build: (_) async => widget.pdfBytes,
              pdfFileName: widget.filename,
              allowPrinting: false,
              allowSharing: false,
              canChangeOrientation: false,
              canChangePageFormat: false,
              canDebug: false,
              padding: const EdgeInsets.all(12),
              scrollViewDecoration: const BoxDecoration(
                color: InstitutionalTheme.creamBackground,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

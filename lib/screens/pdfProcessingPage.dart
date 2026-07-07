import 'dart:io';
import 'package:flutter/material.dart';
import 'package:velocity/models/pdfPageModel.dart';
import 'package:velocity/screens/pdfCompletedPage.dart';
import 'package:velocity/services/PDF%20Toolkit/pdfProcessingEngine.dart';

class PdfProcessingPage extends StatefulWidget {
  final List<PdfPageModel> pages;
  final String originalPdfPath;

  const PdfProcessingPage({
    super.key,
    required this.pages,
    required this.originalPdfPath,
  });

  @override
  State<PdfProcessingPage> createState() => _PdfProcessingPageState();
}

class _PdfProcessingPageState extends State<PdfProcessingPage> {
  double progress = 0;

  @override
  void initState() {
    super.initState();
    _run();
  }

  Future<void> _run() async {
    try {
      // fake progress start
      setState(() => progress = 0.1);

      final result = await PdfProcessingEngine.applyChanges(
        originalPdfPath: widget.originalPdfPath,
        modifiedPages: widget.pages,
        outputDirectoryPath: "/storage/emulated/0/Download", // replace later
      );

      setState(() => progress = 1.0);

      if (!mounted) return;

      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => PdfProcessingCompletePage(resultFiles: result),
        ),
      );
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text("Processing failed: $e")));

      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF121315),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator(value: progress),
            const SizedBox(height: 20),
            Text(
              "Processing PDF...",
              style: const TextStyle(color: Colors.white),
            ),
          ],
        ),
      ),
    );
  }
}

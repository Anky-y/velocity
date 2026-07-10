import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:velocity/models/fileOperationModel.dart';
import 'package:velocity/models/pdfPageModel.dart';
import 'package:velocity/screens/configScreens/pdfToolKitConfigPage.dart';
import 'package:velocity/services/PDF%20Toolkit/pdfLoader.dart';

class PdfToolkitLoaderPage extends StatefulWidget {
  final List<FileOperationItem> operations;

  const PdfToolkitLoaderPage({super.key, required this.operations});

  @override
  State<PdfToolkitLoaderPage> createState() => _PdfToolkitLoaderPageState();
}

class _PdfToolkitLoaderPageState extends State<PdfToolkitLoaderPage> {
  @override
  void initState() {
    super.initState();
    _loadPdf();
  }

  Future<void> _loadPdf() async {
    final pdfPath = widget.operations.first.file.path!;

    final pages = await PdfLoaderService().load(pdfPath);

    if (!mounted) return;

    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => PdfEditorPage(pages: pages, sourcePdfPath: pdfPath )),
    );
  }

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 20),
            Text("Preparing PDF...", style: TextStyle(fontSize: 16)),
          ],
        ),
      ),
    );
  }
}

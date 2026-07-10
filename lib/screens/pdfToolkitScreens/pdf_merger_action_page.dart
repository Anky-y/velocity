import 'package:flutter/material.dart';
import 'package:velocity/models/file_operation_model.dart';

// Example page for Merging
class PdfMergerActionPage extends StatelessWidget {
  final List<FileOperationItem> files;
  const PdfMergerActionPage({super.key, required this.files});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("MERGING PDFS")),
      body: Center(child: Text("Ready to merge ${files.length} files!")),
    );
  }
}

// Example page for Splitting
class PdfSplitterActionPage extends StatelessWidget {
  final List<FileOperationItem> files;
  const PdfSplitterActionPage({super.key, required this.files});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("SPLITTING PDF")),
      body: Center(child: Text("Ready to split ${files.first.file.name}!")),
    );
  }
}
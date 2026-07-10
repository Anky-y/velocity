import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart'; // Keeping your Lucide icon scheme
import 'package:velocity/screens/pdfToolkitScreens/pdf_toolkit_loader_page.dart';
import 'package:velocity/screens/sharedScreens/file_picker_page.dart';
import 'package:velocity/screens/pdfToolkitScreens/pdf_merger_action_page.dart'; // Adjust path as needed

class PdfToolItem {
  final String name;
  final String description;
  final IconData icon;
  final Widget destination;

  const PdfToolItem({
    required this.name,
    required this.description,
    required this.icon,
    required this.destination,
  });
}

final List<PdfToolItem> pdfTools = [
  PdfToolItem(
    name: "PDF Merger",
    description:
        "Combine multiple PDF files into a single continuous document smoothly.",
    icon: LucideIcons.merge200,
    destination: FilePickerPage(
      title: 'PDF Merger',
      subtitle: 'Select PDFs to merge',
      allowMultiple: true,
      allowedExtensions: ['pdf'],
      allowAnyFile: true,
      onFilesPicked: (operations) => PdfMergerActionPage(files: operations),
    ),
  ),
  PdfToolItem(
    name: "PDF TOOLKIT",
    description: "Extract, rotate, delete, or reorder the pages here",
    icon: LucideIcons.fileSpreadsheet200,
    destination: FilePickerPage(
      title: 'Reorder Pages',
      subtitle: 'Select a PDF file',
      allowMultiple: false,
      allowedExtensions: ['pdf'],
      allowAnyFile: true,
      onFilesPicked: (operations) =>
          PdfToolkitLoaderPage(operations: operations),
    ),
  ),
];

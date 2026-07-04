import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart'; // Keeping your Lucide icon scheme
import 'package:velocity/screens/filePickerPage.dart';
import 'package:velocity/screens/placeholderPDFtoolkit.dart'; // Adjust path as needed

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
    description: "Combine multiple PDF files into a single continuous document smoothly.",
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
    name: "Page Reordering",
    description: "Rearrange the sequence of pages within your PDF document visually.",
    icon: LucideIcons.fileSpreadsheet200,
    destination: const FilePickerPage(
      title: 'Reorder Pages', 
      subtitle: 'Select a PDF file',
      allowMultiple: false, 
      allowedExtensions: ['pdf'], 
      allowAnyFile: true,
    ),
  ),
  PdfToolItem(
    name: "Page Deletion",
    description: "Remove unwanted or blank pages from your PDF file effortlessly.",
    icon: LucideIcons.trash2200,
    destination: FilePickerPage(
      title: 'Delete Pages', 
      subtitle: 'Select a PDF file',
      allowMultiple: false, 
      allowedExtensions: ['pdf'], 
      allowAnyFile: true,
      onFilesPicked: (operations) => PdfSplitterActionPage(files: operations),
    ),
  ),
  PdfToolItem(
    name: "Remove Links",
    description: "Strip out all embedded hyperlinks from the PDF document safely.",
    icon: LucideIcons.link2Off200,
    destination: const FilePickerPage(
      title: 'Remove Links', 
      subtitle: 'Select a PDF file',
      allowMultiple: false, 
      allowedExtensions: ['pdf'], 
      allowAnyFile: true,
    ),
  ),
  PdfToolItem(
    name: "PDF Splitter",
    description: "Split a PDF file into multiple smaller documents easily.",
    icon: LucideIcons.scissors200, // Updated icon to avoid duplicate
    destination: const FilePickerPage(
      title: 'Split PDF', 
      subtitle: 'Select a PDF file',
      allowMultiple: false, 
      allowedExtensions: ['pdf'], 
      allowAnyFile: true,
    ),
  ),
];
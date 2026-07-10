
import 'package:pdfx/pdfx.dart';
import 'package:velocity/models/pdf_page_model.dart';

class PdfLoaderService {
  Future<List<PdfPageModel>> load(String pdfPath) async {
    final PdfDocument document = await PdfDocument.openFile(pdfPath);

    final List<PdfPageModel> pages = [];

    for (int i = 1; i <= document.pagesCount; i++) {
      final PdfPage page = await document.getPage(i);

      final PdfPageImage? image = await page.render(
        width: page.width * 2,
        height: page.height * 2,
        format: PdfPageImageFormat.png,
      );

      pages.add(
        PdfPageModel(
          sourcePdfPath: pdfPath,
          originalIndex: i - 1,
          thumbnail: image!.bytes,
        ),
      );

      await page.close();
    }

    await document.close();

    return pages;
  }
}
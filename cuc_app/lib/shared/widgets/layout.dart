import 'package:flutter/widgets.dart';

extension CampusLayout on BuildContext {
  double get pageWidth => MediaQuery.sizeOf(this).width;
  bool get wide => pageWidth >= 850;
  bool get showLessonPane => pageWidth >= 1050;
  double get inset => wide ? (pageWidth >= 1110 ? 32 : 20) : 16;
}

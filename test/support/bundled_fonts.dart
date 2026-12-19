import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

/// Loads the bundled Sora weights once, before widget tests: a font that lands
/// after a test ends schedules a relayout frame the test binding reports as an
/// error. Use with a plain ThemeData (the app theme also asks for Inter, which
/// is downloaded at runtime and not available in tests).
Future<void> loadBundledFonts() async {
  TestWidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;
  for (final w in [FontWeight.w400, FontWeight.w500, FontWeight.w600, FontWeight.w700, FontWeight.w800]) {
    GoogleFonts.sora(fontWeight: w);
  }
  await GoogleFonts.pendingFonts();
}

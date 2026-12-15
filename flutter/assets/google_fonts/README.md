Bundled font files (exact Google Fonts file names) so the app works offline.
`main.dart` sets `GoogleFonts.config.allowRuntimeFetching = false`, so every
weight the theme uses must be here:

- Baloo2-ExtraBold.ttf, Baloo2-Bold.ttf
- Nunito-Regular.ttf, Nunito-SemiBold.ttf, Nunito-Bold.ttf, Nunito-ExtraBold.ttf
- NotoNastaliqUrdu-Regular.ttf, NotoNastaliqUrdu-Bold.ttf
- NotoNaskhArabic-Bold.ttf

The files are the ones google_fonts 9.0.0 downloads at runtime
(fonts.gstatic.com), checked against the SHA-256 hashes in that package.
All four families use the SIL Open Font License 1.1. If you add a new weight
to the theme, add its file here too.

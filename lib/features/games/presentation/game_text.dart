import 'package:flutter/widgets.dart';

/// Returns the game-screen copy for the active application locale.
String gameText(
  BuildContext context,
  String arabic,
  String english,
) {
  return Localizations.localeOf(context).languageCode == 'ar'
      ? arabic
      : english;
}

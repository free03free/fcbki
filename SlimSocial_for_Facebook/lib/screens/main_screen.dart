import 'package:flutter/material.dart';
import 'package:slimsocial_for_facebook/controllers/fb_controller.dart';
import 'package:slimsocial_for_facebook/screens/home_page.dart';
import 'package:slimsocial_for_facebook/screens/public_links_page.dart';

/// The one interface the reader chose in Settings. Everything that "goes
/// home" goes here, so nothing else can take its place.
Widget mainScreen() => switch (PrefController.mainScreen()) {
      'links' => const PublicLinksPage(),
      'groups' => const PublicLinksPage(groups: true),
      _ => const HomePage(),
    };

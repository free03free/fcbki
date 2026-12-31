import 'package:flutter/material.dart';
import 'package:slimsocial_for_facebook/main.dart';
import 'package:slimsocial_for_facebook/screens/kid_page.dart';

const kGroupsFeedKey = 'show_groups_feed';

/// Facebook's own posts of all the groups the account has joined.
const kGroupsFeedUrl = 'https://m.facebook.com/groups/feed/';

/// Off until turned on in settings. It also stays hidden while only the saved
/// groups and pages are allowed, as this feed shows every joined group.
bool get groupsFeedEnabled =>
    (sp.getBool(kGroupsFeedKey) ?? false) &&
    !(sp.getBool('kid_only_saved') ?? false);

/// Opens it in the scroll-only screen: no like or comment can be tapped, and
/// the hiding filters still apply.
Future<void> openGroupsFeed(BuildContext context) =>
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        settings: const RouteSettings(name: 'kid'),
        builder: (_) => const KidPage(url: kGroupsFeedUrl),
      ),
    );

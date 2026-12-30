import 'package:slimsocial_for_facebook/screens/settings_lock_page.dart';
import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:slimsocial_for_facebook/consts.dart';
import 'package:slimsocial_for_facebook/controllers/fb_controller.dart';
import 'package:slimsocial_for_facebook/main.dart';
import 'package:slimsocial_for_facebook/screens/home_page.dart';
import 'package:slimsocial_for_facebook/utils/utils.dart';

/// Whether [url] is a Facebook host the feed's webview is allowed to
/// navigate to, matching [onNavigationRequest]'s own allow-list
/// ([kPermittedHostnamesFb]). A link outside it (Meta's newsroom, the
/// developer site) would be bounced straight back out of the feed anyway,
/// so it is opened directly instead of pushing an empty feed screen.
bool _opensInFeed(String url) {
  final host = Uri.parse(url).host;
  return kPermittedHostnamesFb.any(host.endsWith);
}

/// The "advanced interface": a picker of named Facebook links, shown instead
/// of the raw urls they point to. Only genuinely public pages belong here —
/// see the note on [kDefaultPublicFbLinks] — plus whatever the reader has
/// added themselves after checking it loads without a prompt to sign in.
class PublicLinksPage extends ConsumerStatefulWidget {
  const PublicLinksPage({super.key});

  @override
  ConsumerState<PublicLinksPage> createState() => _PublicLinksPageState();
}

class _PublicLinksPageState extends ConsumerState<PublicLinksPage> {
  late List<NamedFbLink> _customLinks = PrefController.getCustomPublicLinks();

  void _openLink(NamedFbLink link) {
    if (!_opensInFeed(link.url)) {
      unawaited(launchInAppUrl(context, link.url));
      return;
    }
    //sets the feed's starting address before the feed exists, exactly like a
    //link the OS handed the app does in main.dart
    ref.read(fbWebViewProvider.notifier).updateUrl(link.url);
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (context) => const HomePage()),
    );
  }

  Future<void> _addLink() async {
    final nameController = TextEditingController();
    final urlController = TextEditingController(text: 'https://');

    final added = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('add_public_link'.tr()),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameController,
              decoration: InputDecoration(labelText: 'link_name'.tr()),
              autofocus: true,
            ),
            TextField(
              controller: urlController,
              decoration: const InputDecoration(labelText: 'URL'),
              keyboardType: TextInputType.url,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text('cancel'.tr().capitalize()),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text('add'.tr().capitalize()),
          ),
        ],
      ),
    );

    if (added != true) return;

    final name = nameController.text.trim();
    final url = urlController.text.trim();
    final uri = Uri.tryParse(url);
    if (name.isEmpty || uri == null || !uri.hasScheme) {
      showToast('error_trylater'.tr());
      return;
    }

    final link = NamedFbLink.custom(customName: name, url: uri.toString());
    await PrefController.addCustomPublicLink(link);
    setState(() => _customLinks = PrefController.getCustomPublicLinks());
  }

  Future<void> _removeCustomLink(int index) async {
    await PrefController.removeCustomPublicLinkAt(index);
    setState(() => _customLinks = PrefController.getCustomPublicLinks());
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('public_links'.tr().capitalize()),
        actions: [
          IconButton(
            tooltip: 'مجموعاتي',
            icon: const Icon(Icons.groups),
            onPressed: () => Navigator.of(context).pushNamed('/groups'),
          ),
          IconButton(
            tooltip: 'settings'.tr(),
            icon: const Icon(Icons.settings),
            onPressed: () async {
              if (await unlockSettingsIfNeeded(context) && context.mounted) {
                await Navigator.of(context).pushNamed('/settings');
              }
            },
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _addLink,
        child: const Icon(Icons.add),
      ),
      body: ListView(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              'public_links_desc'.tr(),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
          for (final link in kDefaultPublicFbLinks)
            ListTile(
              leading: const Icon(Icons.public),
              title: Text(link.displayName()),
              onTap: () => _openLink(link),
            ),
          if (_customLinks.isNotEmpty) const Divider(),
          for (var i = 0; i < _customLinks.length; i++)
            ListTile(
              leading: const Icon(Icons.star_outline),
              title: Text(_customLinks[i].displayName()),
              onTap: () => _openLink(_customLinks[i]),
              trailing: IconButton(
                icon: const Icon(Icons.delete_outline),
                onPressed: () => _removeCustomLink(i),
              ),
            ),
        ],
      ),
    );
  }
}

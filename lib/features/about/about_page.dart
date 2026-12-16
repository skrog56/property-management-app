import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../shell/focus_ring.dart';
import '../platform_proof/platform_facts.dart';

/// Explains what the pilot is for, and tracks the six-target checklist.
class AboutPage extends StatelessWidget {
  const AboutPage({super.key});

  static const List<_Target> _targets = [
    _Target('Web', Icons.language, 'Chrome, Edge, Safari, Firefox'),
    _Target('Android', Icons.android, 'Phones and tablets'),
    _Target('iOS', Icons.phone_iphone, 'iPhone and iPad'),
    _Target('Linux', Icons.desktop_windows_outlined, 'GTK desktop'),
    _Target('macOS', Icons.laptop_mac, 'Apple silicon and Intel'),
    _Target('Windows', Icons.window_outlined, 'Win32 desktop'),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final current = PlatformFacts.platformName;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Property Management App',
                  style: theme.textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                Text(
                  'Livestock transfers, from one codebase on every device. '
                  'Properties, paddocks, movements and templates are stored '
                  'on this device.',
                  style: theme.textTheme.bodyMedium,
                ),
                const SizedBox(height: 12),
                const _BuildIdentity(),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Target platforms', style: theme.textTheme.titleMedium),
                const Divider(height: 20),
                for (final target in _targets)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    leading: Icon(target.icon),
                    title: Text(target.name),
                    subtitle: Text(target.detail),
                    trailing: target.name == current
                        ? Chip(
                            label: const Text('you are here'),
                            backgroundColor: theme.colorScheme.primaryContainer,
                            side: BorderSide.none,
                          )
                        : null,
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Not yet built', style: theme.textTheme.titleMedium),
                const Divider(height: 20),
                Text(
                  'There is no backend: no accounts, no roles, no syncing '
                  'between devices, and no admin approvals. Paddock mapping, '
                  'camera tag scanning and reporting are still to come.',
                  style: theme.textTheme.bodyMedium,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          clipBehavior: Clip.antiAlias,
          child: Ringed(
            shape: Ringed.tile,
            child: ListTile(
              leading: const Icon(Icons.description_outlined),
              title: const Text('Licences'),
              subtitle: const Text(
                'For the fonts, icons and packages this app is built with',
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => showLicensePage(
                context: context,
                applicationName: 'Property Management App',
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Lets any build, release included, be identified from a screenshot.
class _BuildIdentity extends StatelessWidget {
  const _BuildIdentity();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return FutureBuilder<PackageInfo>(
      future: PackageInfo.fromPlatform(),
      builder: (context, snapshot) {
        final info = snapshot.data;
        return SelectableText(
          [
            PlatformFacts.platformName,
            if (info != null) 'v${info.version}+${info.buildNumber}',
            PlatformFacts.buildMode,
          ].join(' · '),
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        );
      },
    );
  }
}

@immutable
class _Target {
  const _Target(this.name, this.icon, this.detail);

  final String name;
  final IconData icon;
  final String detail;
}

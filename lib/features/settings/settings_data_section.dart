import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'app_settings_provider.dart';
import 'gedcom_tools.dart';

/// The "Data & Backup" group: backup entry point, GEDCOM tools, backup
/// preferences and the data-quality screens.
class SettingsDataSection extends ConsumerWidget {
  const SettingsDataSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final backupAutoAsync = ref.watch(backupAutoEnabledProvider);
    final backupFrequencyAsync = ref.watch(backupFrequencyProvider);
    final backupWifiOnlyAsync = ref.watch(backupWifiOnlyProvider);
    final backupEncryptAsync = ref.watch(backupEncryptProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Data & Backup',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        Card(
          child: ListTile(
            leading: const Icon(Icons.backup_outlined),
            title: const Text('Backup & Restore'),
            subtitle: const Text('Export or restore your family tree data.'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push('/backup'),
          ),
        ),
        const SizedBox(height: 8),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.cloud_sync_outlined),
                    SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Backup Preferences',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Auto Backup'),
                  subtitle: const Text('Enable scheduled backups later.'),
                  value: backupAutoAsync.value ?? backupAutoEnabledDefault,
                  onChanged: backupAutoAsync.isLoading
                      ? null
                      : (value) => ref
                            .read(backupAutoEnabledProvider.notifier)
                            .set(value),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<BackupFrequency>(
                  initialValue:
                      backupFrequencyAsync.value ?? backupFrequencyDefault,
                  decoration: const InputDecoration(
                    labelText: 'Backup Frequency',
                    prefixIcon: Icon(Icons.event_repeat_outlined),
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: BackupFrequency.daily,
                      child: Text('Daily'),
                    ),
                    DropdownMenuItem(
                      value: BackupFrequency.weekly,
                      child: Text('Weekly'),
                    ),
                    DropdownMenuItem(
                      value: BackupFrequency.monthly,
                      child: Text('Monthly'),
                    ),
                  ],
                  onChanged: backupFrequencyAsync.isLoading
                      ? null
                      : (value) {
                          if (value == null) return;
                          ref.read(backupFrequencyProvider.notifier).set(value);
                        },
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Wi-Fi Only'),
                  subtitle: const Text('Prefer Wi-Fi for automatic backups.'),
                  value: backupWifiOnlyAsync.value ?? backupWifiOnlyDefault,
                  onChanged: backupWifiOnlyAsync.isLoading
                      ? null
                      : (value) => ref
                            .read(backupWifiOnlyProvider.notifier)
                            .set(value),
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Encrypt Backup'),
                  subtitle: const Text('Protect backups with a password.'),
                  value: backupEncryptAsync.value ?? backupEncryptDefault,
                  onChanged: backupEncryptAsync.isLoading
                      ? null
                      : (value) =>
                            ref.read(backupEncryptProvider.notifier).set(value),
                ),
              ],
            ),
          ),
        ),
        Card(
          child: ListTile(
            leading: const Icon(Icons.flag_outlined),
            title: const Text('Marked Duplicates'),
            subtitle: const Text(
              'Review pairs you manually flagged as possible duplicates.',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.go('/duplicates/marked'),
          ),
        ),
        Card(
          child: ListTile(
            leading: const Icon(Icons.fact_check_outlined),
            title: const Text('Integrity Check'),
            subtitle: const Text(
              'Scan for impossible relationships and circular links.',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.go('/integrity'),
          ),
        ),
        Card(
          child: ListTile(
            leading: const Icon(Icons.notifications_active_outlined),
            title: const Text('Backup Reminder'),
            subtitle: const Text('Coming soon: remind me to backup regularly.'),
            trailing: const Chip(label: Text('Soon')),
            onTap: () {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Backup reminder will be added later.'),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 16),
        const GedcomToolsSection(),
      ],
    );
  }
}

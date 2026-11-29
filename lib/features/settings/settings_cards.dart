import 'package:flutter/material.dart';

/// A settings card with a heading row, a description and a dropdown.
///
/// The recurring shape of the settings page: icon + title, one-line
/// description, then the selector. Behaviour is identical to the card blocks
/// it replaces — the dropdown is disabled while its provider is loading.
class SettingsDropdownCard<T> extends StatelessWidget {
  const SettingsDropdownCard({
    super.key,
    required this.icon,
    required this.title,
    required this.description,
    required this.labelText,
    required this.prefixIcon,
    required this.value,
    required this.loading,
    required this.items,
    required this.onChanged,
    this.footer,
  });

  final IconData icon;
  final String title;
  final String description;
  final String labelText;
  final IconData prefixIcon;
  final T? value;
  final bool loading;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?> onChanged;
  final String? footer;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              description,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<T>(
              initialValue: value,
              decoration: InputDecoration(
                labelText: labelText,
                prefixIcon: Icon(prefixIcon),
              ),
              items: items,
              onChanged: loading ? null : onChanged,
            ),
            if (footer != null) ...[
              const SizedBox(height: 8),
              Text(footer!, style: Theme.of(context).textTheme.bodySmall),
            ],
          ],
        ),
      ),
    );
  }
}

/// A settings card with a single switch row.
class SettingsSwitchCard extends StatelessWidget {
  const SettingsSwitchCard({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.loading,
    required this.onChanged,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool value;
  final bool loading;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: SwitchListTile(
        secondary: Icon(icon),
        title: Text(title),
        subtitle: Text(subtitle),
        value: value,
        onChanged: loading ? null : onChanged,
      ),
    );
  }
}

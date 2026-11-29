import 'package:flutter/material.dart';

import '../../app/brand_background.dart';

import 'settings_about_section.dart';
import 'settings_appearance_section.dart';
import 'settings_data_section.dart';

/// The settings shell: app bar, branding and the sections in order.
///
/// Each section is a ConsumerWidget watching its own providers, so a change
/// rebuilds only that section instead of the whole page.
class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  static const String appVersion = '1.0.0';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Settings'),
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
      ),
      body: Stack(
        children: [
          const Positioned.fill(
            child: BrandWatermark(
              alignment: Alignment.topRight,
              opacity: 0.03,
              scale: 1.08,
              padding: EdgeInsets.only(top: 12, right: 8),
            ),
          ),
          ListView(
            padding: const EdgeInsets.all(16),
            children: const [
              AppInfoCard(),
              SizedBox(height: 16),
              SettingsDataSection(),
              SizedBox(height: 16),
              SettingsAppearanceSection(),
              SizedBox(height: 16),
              SettingsAboutSection(appVersion: appVersion),
              SizedBox(height: 30),
            ],
          ),
        ],
      ),
    );
  }
}

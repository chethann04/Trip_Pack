import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/config/app_config.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/crash_logger.dart';

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final errors = CrashLogger.recentEntries;

    return Scaffold(
      appBar: AppBar(title: const Text('Attribution & privacy')),
      body: ListView(
        padding: const EdgeInsets.all(AppTokens.s16),
        children: [
          Text('Privacy note', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: AppTokens.s8),
          const Card(
            child: Padding(
              padding: EdgeInsets.all(AppTokens.s16),
              child: Text(
                '• Your live GPS location stays strictly on your device and is never uploaded.\n'
                '• Trips, routes, and map areas are stored locally so they work in airplane mode.\n'
                '• No Google reviews are copied or stored; review links open Google Maps directly.\n'
                '• AI suggestions (when enabled) never receive names or contact details and only rank real places returned by search.',
              ),
            ),
          ),
          const SizedBox(height: AppTokens.s16),
          Text('Data & map attribution',
              style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: AppTokens.s8),
          ...AppConfig.attributions.map(
            (attr) => Card(
              margin: const EdgeInsets.only(bottom: AppTokens.s8),
              child: ListTile(
                title: Text(attr['title']!),
                subtitle: Text(attr['detail']!),
                trailing: const Icon(Icons.open_in_new, size: 18),
                onTap: () => launchUrl(
                  Uri.parse(attr['url']!),
                  mode: LaunchMode.externalApplication,
                ),
              ),
            ),
          ),
          const SizedBox(height: AppTokens.s16),
          Text('Recent local diagnostics (${errors.length})',
              style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: AppTokens.s8),
          if (errors.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(AppTokens.s16),
                child: Text('No errors recorded in this session.'),
              ),
            )
          else
            Card(
              child: Padding(
                padding: const EdgeInsets.all(AppTokens.s12),
                child: Text(
                  errors.reversed.take(10).join('\n\n'),
                  style: const TextStyle(fontSize: 12),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

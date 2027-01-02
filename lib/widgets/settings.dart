import 'package:material_ui/material_ui.dart';

import '../state/preferences.dart';
import '../theme.dart';
import 'common.dart';

/// A heading in the Account screen.
class SettingsTitle extends StatelessWidget {
  const SettingsTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 24, 4, 8),
    child: Semantics(header: true, child: Text(text, style: Theme.of(context).textTheme.titleMedium)),
  );
}

/// Light, dark, or as the device is set.
class LookPanel extends StatelessWidget {
  const LookPanel({super.key});

  @override
  Widget build(BuildContext context) {
    final preferences = PreferencesScope.of(context);
    return ListenableBuilder(
      listenable: preferences,
      builder: (context, _) => Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Appearance', style: Theme.of(context).textTheme.bodyLarge!.copyWith(fontWeight: FontWeight.w600)),
            const SizedBox(height: 12),
            SegmentedButton<ThemeMode>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: ThemeMode.system, label: Text('Automatic')),
                ButtonSegment(value: ThemeMode.light, label: Text('Light')),
                ButtonSegment(value: ThemeMode.dark, label: Text('Dark')),
              ],
              selected: {preferences.look},
              onSelectionChanged: (s) => preferences.setLook(s.first),
            ),
            if (preferences.look == ThemeMode.system) ...[
              const SizedBox(height: 8),
              Text(
                'Follows this device’s own setting.',
                style: Theme.of(context).textTheme.bodyMedium!.copyWith(color: Palette.of(context).quiet),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

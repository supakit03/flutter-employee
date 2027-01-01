import 'package:material_ui/material_ui.dart';

import '../data/employee_source.dart';
import '../data/models.dart';
import '../theme.dart';
import 'layout.dart';
import 'loading_ring.dart';

IconData kindIcon(String kind) => switch (kind) {
  'requisition' => Icons.shopping_cart_outlined,
  'expense_claim' => Icons.receipt_long_outlined,
  'leave' => Icons.event_outlined,
  'overtime' => Icons.schedule_outlined,
  _ => Icons.task_alt_outlined,
};

/// Keeps content readable on wide screens.
class Centered extends StatelessWidget {
  const Centered({required this.child, this.maxWidth = Sizes.maxWidth, super.key});

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) => Center(
    // Only as tall as its content, also at the bottom of a page.
    heightFactor: 1,
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: child,
    ),
  );
}

/// A white box with a thin line around it.
class Panel extends StatelessWidget {
  const Panel({
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(16),
    this.selected = false,
    super.key,
  });

  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsets padding;

  /// It is what shows beside the list.
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Material(
      color: selected ? p.selected : p.card,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Sizes.radius),
        side: BorderSide(color: selected ? p.link : p.line),
      ),
      child: InkWell(
        onTap: onTap,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

enum Tone { quiet, success, warning, danger }

extension ToneColors on Tone {
  (Color text, Color fill) colors(Palette p) => switch (this) {
    Tone.quiet => (p.quiet, p.fill),
    Tone.success => (p.success, p.successFill),
    Tone.warning => (p.warning, p.warningFill),
    Tone.danger => (p.danger, p.dangerFill),
  };
}

Tone statusTone(RequestStatus status) => switch (status) {
  RequestStatus.waiting => Tone.warning,
  RequestStatus.approved || RequestStatus.paid || RequestStatus.ordered => Tone.success,
  RequestStatus.rejected => Tone.danger,
  RequestStatus.draft || RequestStatus.cancelled => Tone.quiet,
};

class Pill extends StatelessWidget {
  const Pill(this.text, this.tone, {super.key});

  final String text;
  final Tone tone;

  @override
  Widget build(BuildContext context) {
    final (color, fill) = tone.colors(Palette.of(context));
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(color: fill, borderRadius: BorderRadius.circular(99)),
      child: Text(
        text,
        style: TextStyle(color: color, fontSize: 12.5, fontWeight: FontWeight.w600),
      ),
    );
  }
}

/// A colored box with a message: a warning, an error, or a note.
class Notice extends StatelessWidget {
  const Notice(this.text, {this.tone = Tone.warning, this.icon, super.key});

  final String text;
  final Tone tone;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final (color, fill) = tone.colors(p);
    return Semantics(
      liveRegion: tone == Tone.danger,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: fill, borderRadius: BorderRadius.circular(12)),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon ?? (tone == Tone.quiet ? Icons.info_outline : Icons.error_outline), size: 20, color: color),
            const SizedBox(width: 10),
            Expanded(child: Text(text, style: Theme.of(context).textTheme.bodyMedium)),
          ],
        ),
      ),
    );
  }
}

/// Shown instead of a list: nothing here, or it couldn't be loaded.
class Blank extends StatelessWidget {
  const Blank({required this.icon, required this.title, required this.text, this.action, this.onAction, super.key});

  final IconData icon;
  final String title;
  final String text;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 72, 32, 32),
      child: Column(
        children: [
          Icon(icon, size: 44, color: p.quiet),
          const SizedBox(height: 16),
          Text(title, style: t.titleMedium, textAlign: TextAlign.center),
          const SizedBox(height: 6),
          Text(
            text,
            style: t.bodyMedium!.copyWith(color: p.quiet),
            textAlign: TextAlign.center,
          ),
          if (action != null) ...[
            const SizedBox(height: 20),
            OutlinedButton(onPressed: onAction, child: Text(action!)),
          ],
        ],
      ),
    );
  }
}

/// A full-width button that shows it's working and can't be pressed twice.
class BusyButton extends StatelessWidget {
  const BusyButton({required this.label, required this.busy, required this.onPressed, this.color, super.key});

  final String label;
  final bool busy;
  final VoidCallback? onPressed;
  final Color? color;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    child: FilledButton(
      style: color == null ? null : FilledButton.styleFrom(backgroundColor: color),
      onPressed: busy ? null : onPressed,
      child: busy ? LoadingRing.small(label: '$label, working') : Text(label),
    ),
  );
}

/// A form field with its label above, as in BizCore.
class LabeledField extends StatelessWidget {
  const LabeledField({required this.label, required this.child, super.key});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      ExcludeSemantics(
        child: Text(label, style: Theme.of(context).textTheme.bodyMedium!.copyWith(fontWeight: FontWeight.w600)),
      ),
      const SizedBox(height: 8),
      Semantics(label: label, child: child),
    ],
  );
}

/// A titled box of rows with lines between them.
class Section extends StatelessWidget {
  const Section({required this.title, required this.rows, this.trailing, super.key});

  final String title;
  final List<Widget> rows;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 8, bottom: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: Row(
            children: [
              Expanded(
                child: Semantics(header: true, child: Text(title, style: Theme.of(context).textTheme.titleMedium)),
              ),
              ?trailing,
            ],
          ),
        ),
        Panel(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              for (final (i, row) in rows.indexed) ...[if (i > 0) const Divider(indent: 16, endIndent: 16), row],
            ],
          ),
        ),
      ],
    ),
  );
}

const tabular = TextStyle(fontFeatures: [FontFeature.tabularFigures()]);

/// A row with a title, something quieter under it, and a value on the right.
class ValueRow extends StatelessWidget {
  const ValueRow(this.title, {this.detail, this.value, this.strong = false, super.key});

  final String title;
  final String? detail;
  final String? value;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: LayoutBuilder(
        builder: (context, box) => Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: t.bodyMedium!.copyWith(fontWeight: strong ? FontWeight.w700 : FontWeight.w500)),
                  if (detail != null && detail!.isNotEmpty)
                    Text(detail!, style: t.labelMedium!.copyWith(color: Palette.of(context).quiet)),
                ],
              ),
            ),
            if (value != null) ...[
              const SizedBox(width: 16),
              ConstrainedBox(
                // A long value wraps before it pushes the title away.
                constraints: BoxConstraints(maxWidth: box.maxWidth * 0.55),
                child: Text(
                  value!,
                  textAlign: TextAlign.end,
                  style: t.bodyMedium!.merge(tabular).copyWith(fontWeight: strong ? FontWeight.w700 : null),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// A short value sits beside its label; a long one, such as a note, below it.
class FactRow extends StatelessWidget {
  const FactRow(this.label, this.value, {super.key});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final name = Text(label, style: t.bodyMedium!.copyWith(color: Palette.of(context).quiet));
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: value.length > 28 || value.contains('\n')
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                name,
                const SizedBox(height: 2),
                Text(value, style: t.bodyMedium),
              ],
            )
          : Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              spacing: 16,
              children: [
                Flexible(child: name),
                Flexible(
                  child: Text(value, style: t.bodyMedium, textAlign: TextAlign.end),
                ),
              ],
            ),
    );
  }
}

const loading = Padding(
  padding: EdgeInsets.only(top: 96),
  child: Center(child: LoadingRing(label: 'Loading')),
);

/// Around the content of a tab, and above the device's own bar at the bottom
/// when the tabs aren't there.
EdgeInsets tabPadding(BuildContext context) =>
    EdgeInsets.fromLTRB(Sizes.gutter, 24, Sizes.gutter, 24 + MediaQuery.paddingOf(context).bottom);

/// A tab: a big title, and content that reloads when pulled down.
class TabPage extends StatelessWidget {
  const TabPage({
    required this.title,
    required this.children,
    required this.onRefresh,
    this.subtitle,
    this.trailing,
    this.maxWidth = Sizes.maxWidth,
    super.key,
  });

  final String title;
  final String? subtitle;
  final Widget? trailing;
  final Future<void> Function() onRefresh;
  final List<Widget> children;

  /// [Sizes.maxColumns] when the children make use of a wide screen.
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: Centered(
          maxWidth: maxWidth,
          child: Padding(
            padding: tabPadding(context),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Semantics(header: true, child: Text(title, style: t.headlineMedium)),
                          if (subtitle != null) ...[
                            const SizedBox(height: 4),
                            Text(subtitle!, style: t.bodyMedium!.copyWith(color: Palette.of(context).quiet)),
                          ],
                        ],
                      ),
                    ),
                    ?trailing,
                  ],
                ),
                const SizedBox(height: 16),
                ...children,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A screen opened on top of the tabs, with its buttons in reach of a thumb.
class PushedPage extends StatelessWidget {
  const PushedPage({
    required this.title,
    required this.main,
    this.top = const [],
    this.aside = const [],
    this.buttons = const [],
    super.key,
  });

  final String title;

  /// Above everything, such as what went wrong.
  final List<Widget> top;
  final List<Widget> main;

  /// Under [main] on a phone, and beside them where there is room.
  final List<Widget> aside;
  final List<Widget> buttons;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Scaffold(
      appBar: AppBar(
        // Beside a list there is no way back to show.
        titleSpacing: ModalRoute.of(context)?.impliesAppBarDismissal ?? false ? 0 : Sizes.gutter,
        title: Text(title, style: Theme.of(context).textTheme.titleMedium),
      ),
      body: SafeArea(
        top: false,
        bottom: false,
        child: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          child: Centered(
            maxWidth: aside.isEmpty ? Sizes.maxWidth : Sizes.maxColumns,
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                Sizes.gutter,
                4,
                Sizes.gutter,
                32 + (buttons.isEmpty ? MediaQuery.paddingOf(context).bottom : 0),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ...top,
                  SideBySide(key: const ValueKey('content'), left: main, right: aside),
                ],
              ),
            ),
          ),
        ),
      ),
      bottomNavigationBar: buttons.isEmpty
          ? null
          : DecoratedBox(
              decoration: BoxDecoration(
                color: p.card,
                border: Border(top: BorderSide(color: p.line)),
              ),
              child: SafeArea(
                top: false,
                child: Centered(
                  maxWidth: aside.isEmpty ? Sizes.maxWidth : Sizes.maxColumns,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(Sizes.gutter, 12, Sizes.gutter, 12),
                    child: LayoutBuilder(
                      // Under the right-hand column, near the thumb, rather than as wide as a tablet.
                      builder: (context, box) => Padding(
                        padding: EdgeInsets.only(left: box.maxWidth >= Sizes.columns ? box.maxWidth / 2 + 12 : 0),
                        child: Row(spacing: 12, children: [for (final b in buttons) Expanded(child: b)]),
                      ),
                    ),
                  ),
                ),
              ),
            ),
    );
  }
}

/// A field that opens a picker instead of the keyboard.
class PickerField extends StatelessWidget {
  const PickerField({required this.label, required this.value, required this.onTap, this.icon, this.hint, super.key});

  final String label;
  final String? value;
  final String? hint;
  final IconData? icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final t = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ExcludeSemantics(
          child: Text(label, style: t.bodyMedium!.copyWith(fontWeight: FontWeight.w600)),
        ),
        const SizedBox(height: 8),
        Semantics(
          button: true,
          label: label,
          child: Material(
            color: p.card,
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: p.line),
            ),
            child: InkWell(
              onTap: () {
                FocusScope.of(context).unfocus();
                onTap();
              },
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 54),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  child: Row(
                    spacing: 8,
                    children: [
                      Expanded(
                        child: Text(
                          value ?? hint ?? '',
                          style: t.bodyLarge!.copyWith(color: value == null ? p.quiet : p.ink),
                        ),
                      ),
                      Icon(icon ?? Icons.expand_more, size: 20, color: p.quiet),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Lets the person pick one of a few things in a sheet.
Future<T?> pickOne<T>(
  BuildContext context, {
  required String title,
  required List<(T, String, String?)> options,
  T? selected,
}) => showModalBottomSheet<T>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  builder: (context) {
    final p = Palette.of(context);
    final t = Theme.of(context).textTheme;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Semantics(header: true, child: Text(title, style: t.titleLarge)),
            ),
            for (final (value, label, detail) in options)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                title: Text(label, style: t.bodyLarge!.copyWith(fontWeight: FontWeight.w500)),
                subtitle: detail == null ? null : Text(detail, style: t.labelMedium!.copyWith(color: p.quiet)),
                trailing: value == selected ? Icon(Icons.check, color: p.link) : null,
                selected: value == selected,
                selectedColor: p.link,
                onTap: () => Navigator.of(context).pop(value),
              ),
          ],
        ),
      ),
    );
  },
);

/// Runs a form's action once at a time and keeps the message when it fails.
mixin Submits<T extends StatefulWidget> on State<T> {
  bool busy = false;
  String? error;

  /// Whether [action] worked.
  Future<bool> submit(Future<void> Function() action) async {
    if (busy) return false;
    FocusScope.of(context).unfocus();
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await action();
    } on EmployeeException catch (e) {
      error = e.full;
    }
    if (mounted) setState(() => busy = false);
    return error == null;
  }

  List<Widget> get errorBox => [
    if (error != null) ...[Notice(error!, tone: Tone.danger), const SizedBox(height: 16)],
  ];
}

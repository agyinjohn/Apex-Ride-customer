import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/theme.dart';

void showError(BuildContext context, Object error) {
  final msg = error is ApiException ? error.message : 'Something went wrong. Please try again.';
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
}

void showInfo(BuildContext context, String msg) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
}

Future<bool> confirm(BuildContext context, String title, String message, {String yes = 'Yes', String no = 'No', bool danger = false}) async {
  final r = await showModalBottomSheet<bool>(
    context: context,
    builder: (c) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const SheetHandle(),
          Text(title, style: AppText.headline),
          const SizedBox(height: 8),
          Text(message, style: TextStyle(fontSize: 16, color: textMuted(c))),
          const SizedBox(height: 24),
          FilledButton(
            style: danger ? FilledButton.styleFrom(backgroundColor: Brand.danger) : null,
            onPressed: () => Navigator.pop(c, true),
            child: Text(yes),
          ),
          const SizedBox(height: 10),
          OutlinedButton(onPressed: () => Navigator.pop(c, false), child: Text(no)),
        ]),
      ),
    ),
  );
  return r ?? false;
}

/// Rounded grey tile used for icons in lists.
class IconTile extends StatelessWidget {
  const IconTile(this.icon, {super.key, this.size = 48, this.color});
  final IconData icon;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: surfaceMuted(context), borderRadius: BorderRadius.circular(Radii.tile * size / 64)),
        child: Icon(icon, size: size * 0.48, color: color ?? textMuted(context)),
      );
}

/// A grey circular icon button, like the filter and close buttons.
class CircleButton extends StatelessWidget {
  const CircleButton({super.key, required this.icon, required this.onPressed, this.size = 52, this.elevated = false, this.tooltip});
  final IconData icon;
  final VoidCallback? onPressed;
  final double size;
  final bool elevated;
  final String? tooltip;

  @override
  Widget build(BuildContext context) => Semantics(
        // Icon-only button: the tooltip is its name for screen readers.
        button: true,
        label: tooltip,
        child: Material(
          color: elevated ? surfaceCard(context) : surfaceMuted(context),
          shape: const CircleBorder(),
          elevation: elevated ? 4 : 0,
          shadowColor: Colors.black38,
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onPressed,
            child: Tooltip(
              message: tooltip ?? '',
              excludeFromSemantics: true,
              child: SizedBox(width: size, height: size, child: Icon(icon, size: size * 0.46, color: inkOrWhite(context))),
            ),
          ),
        ),
      );
}

/// Small grey pill button, like "Add rating" and "Rebook".
class SoftButton extends StatelessWidget {
  const SoftButton({super.key, required this.label, required this.onPressed, this.icon});
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final style = FilledButton.styleFrom(
      backgroundColor: surfaceMuted(context),
      foregroundColor: inkOrWhite(context),
      minimumSize: const Size(0, 46),
      padding: const EdgeInsets.symmetric(horizontal: 20),
      textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
    );
    return icon == null
        ? FilledButton(style: style, onPressed: onPressed, child: Text(label))
        : FilledButton.icon(style: style, onPressed: onPressed, icon: Icon(icon, size: 20), label: Text(label));
  }
}

/// A white rounded section on a grey page, used in stacked sheets.
class SectionCard extends StatelessWidget {
  const SectionCard({super.key, required this.child, this.title, this.action, this.padding = const EdgeInsets.fromLTRB(24, 22, 24, 22)});
  final Widget child;
  final String? title;
  final Widget? action;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(top: 10),
        padding: padding,
        decoration: BoxDecoration(color: surfaceCard(context), borderRadius: BorderRadius.circular(Radii.card)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (title != null) ...[
            Row(children: [Expanded(child: Text(title!, style: AppText.section)), if (action != null) action!]),
            const SizedBox(height: 14),
          ],
          child,
        ]),
      );
}

class SheetHandle extends StatelessWidget {
  const SheetHandle({super.key});

  @override
  Widget build(BuildContext context) => Center(
        child: Container(
          width: 44,
          height: 5,
          margin: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(color: isDark(context) ? Colors.white24 : const Color(0xFFD9DDE2), borderRadius: BorderRadius.circular(3)),
        ),
      );
}

/// Pickup, stops and drop-off joined by a line, as in the trip sheet.
class RouteSteps extends StatelessWidget {
  const RouteSteps({super.key, required this.stops, this.trailing, this.dimmed = const {}});

  /// Addresses from pickup to drop-off.
  final List<String> stops;

  /// Optional widget per row, by index.
  final Map<int, Widget>? trailing;

  /// Indexes shown in grey (for example places already passed).
  final Set<int> dimmed;

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < stops.length; i++) {
      final first = i == 0, last = i == stops.length - 1;
      rows.add(IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SizedBox(
            width: 28,
            child: Column(children: [
              Expanded(child: first ? const SizedBox() : Center(child: Container(width: 2.5, color: inkOrWhite(context)))),
              _Dot(kind: first ? _DotKind.start : last ? _DotKind.end : _DotKind.mid),
              Expanded(child: last ? const SizedBox() : Center(child: Container(width: 2.5, color: inkOrWhite(context)))),
            ]),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Text(stops[i],
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 17, color: dimmed.contains(i) ? textMuted(context) : null)),
            ),
          ),
          if (trailing?[i] != null) Center(child: trailing![i]),
        ]),
      ));
    }
    return Column(children: rows);
  }
}

enum _DotKind { start, mid, end }

class _Dot extends StatelessWidget {
  const _Dot({required this.kind});
  final _DotKind kind;

  @override
  Widget build(BuildContext context) {
    final ink = inkOrWhite(context);
    return switch (kind) {
      _DotKind.start => Container(
          width: 22,
          height: 22,
          decoration: const BoxDecoration(color: Brand.accent, shape: BoxShape.circle),
          child: Center(child: Container(width: 8, height: 8, decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle))),
        ),
      _DotKind.mid => Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(color: surfaceCard(context), shape: BoxShape.circle, border: Border.all(color: ink, width: 2.5)),
        ),
      _DotKind.end => Container(
          width: 22,
          height: 22,
          decoration: BoxDecoration(color: ink, shape: BoxShape.circle),
          child: Center(child: Container(width: 8, height: 8, decoration: BoxDecoration(color: surfaceCard(context), shape: BoxShape.circle))),
        ),
    };
  }
}

/// First line of an address, and the rest.
(String, String) splitAddress(String address) {
  final i = address.indexOf(',');
  if (i < 0) return (address, '');
  return (address.substring(0, i).trim(), address.substring(i + 1).trim());
}

const paymentLabels = {'CASH': 'Cash', 'MOMO': 'Mobile Money', 'WALLET': 'Apex Wallet'};

/// A small coloured badge for a payment method.
class PaymentBadge extends StatelessWidget {
  const PaymentBadge(this.method, {super.key});
  final String method;

  @override
  Widget build(BuildContext context) {
    final (color, icon) = switch (method) {
      'MOMO' => (const Color(0xFFF5B301), Icons.phone_iphone),
      'WALLET' => (Brand.ink, Icons.account_balance_wallet),
      _ => (Brand.success, Icons.payments),
    };
    return Container(
      width: 44,
      height: 30,
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(6)),
      child: Icon(icon, color: Colors.white, size: 18),
    );
  }
}

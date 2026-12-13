// lib/core/gahza_ui.dart
//
// Shared pieces of the Gahza design (same look as the Requests reply screen,
// booking details and auth screens): aubergine header with a serif title and
// one pink italic word, white cards with a soft border, small uppercase
// section labels, icon tiles and a sticky bottom action bar.
import 'package:flutter/material.dart';

import 'theme.dart';

/// Soft lilac-grey used for secondary text on the aubergine header.
const kHeaderSoft = Color(0xFFDCCFDD);

/// The aubergine block at the top of a screen (rounded bottom corners).
class GahzaHeaderShell extends StatelessWidget {
  const GahzaHeaderShell({super.key, required this.child, this.bottom = 22});
  final Widget child;
  final double bottom;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: EdgeInsets.fromLTRB(
      20,
      MediaQuery.paddingOf(context).top + 12,
      20,
      bottom,
    ),
    decoration: const BoxDecoration(
      color: ZColors.aubergine,
      borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
    ),
    child: child,
  );
}

/// Header with optional back button and actions, a 3-part serif title
/// (`['Set up your ', 'studio', '.']` → middle part pink italic) and a
/// subtitle. [child] goes under the subtitle (e.g. a progress bar).
class GahzaHeader extends StatelessWidget {
  const GahzaHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.onBack,
    this.actions = const [],
    this.child,
  });

  final List<String> title;
  final String? subtitle;
  final VoidCallback? onBack;
  final List<Widget> actions;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    return GahzaHeaderShell(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (onBack != null || actions.isNotEmpty) ...[
            Row(
              children: [
                if (onBack != null)
                  HeaderIconButton(
                    icon: Icons.arrow_back_ios_new_rounded,
                    tooltip: MaterialLocalizations.of(
                      context,
                    ).backButtonTooltip,
                    onTap: onBack!,
                  ),
                const Spacer(),
                for (final a in actions) ...[const SizedBox(width: 8), a],
              ],
            ),
            const SizedBox(height: 14),
          ],
          GahzaTitle(parts: title, size: 32, color: Colors.white),
          if (subtitle != null) ...[
            const SizedBox(height: 6),
            Text(
              subtitle!,
              style: ZType.ui(
                size: 13.5,
                color: kHeaderSoft,
              ).copyWith(height: 1.4),
            ),
          ],
          if (child != null) ...[const SizedBox(height: 16), child!],
        ],
      ),
    );
  }
}

/// Serif title with the middle part in pink italic (Gahza signature).
class GahzaTitle extends StatelessWidget {
  const GahzaTitle({
    super.key,
    required this.parts,
    this.size = 30,
    this.color,
  });
  final List<String> parts;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final base = ZType.display(
      size: size,
      color: color ?? ZColors.ink,
    ).copyWith(height: 1.05);
    final onDark = color == Colors.white;
    return Text.rich(
      TextSpan(
        style: base,
        children: [
          TextSpan(text: parts.isNotEmpty ? parts[0] : ''),
          if (parts.length > 1)
            TextSpan(
              text: parts[1],
              style: ZType.display(
                size: size,
                italic: true,
                color: onDark ? ZColors.pinkLight : ZColors.rosewood,
              ),
            ),
          if (parts.length > 2) TextSpan(text: parts[2]),
        ],
      ),
    );
  }
}

/// Round translucent button for the aubergine header.
class HeaderIconButton extends StatelessWidget {
  const HeaderIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });
  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Material(
      color: Colors.white.withValues(alpha: 0.13),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: 44,
          height: 44,
          child: Icon(
            icon,
            size: 19,
            color: onTap == null ? Colors.white38 : Colors.white,
          ),
        ),
      ),
    ),
  );
}

/// White card with a soft border, radius 20.
class GahzaCard extends StatelessWidget {
  const GahzaCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
  });
  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: padding,
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: ZColors.line),
    ),
    child: child,
  );
}

/// Small uppercase rosewood label with an icon ("AI BOOKING BRIEF" style).
class GahzaLabel extends StatelessWidget {
  const GahzaLabel(this.text, {super.key, required this.icon, this.trailing});
  final String text;
  final IconData icon;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Row(
      children: [
        Icon(icon, size: 15, color: ZColors.rosewoodDark),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            text.toUpperCase(),
            style: ZType.ui(
              size: 11,
              weight: FontWeight.w700,
              color: ZColors.rosewoodDark,
            ).copyWith(letterSpacing: 1.2),
          ),
        ),
        ?trailing,
      ],
    ),
  );
}

/// Row with a blush icon circle, title, subtitle and chevron.
class GahzaTile extends StatelessWidget {
  const GahzaTile({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.onTap,
    this.trailing,
    this.danger = false,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;
  final Widget? trailing;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final fg = danger ? ZColors.danger : ZColors.rosewoodDark;
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: danger
                    ? ZColors.danger.withValues(alpha: 0.08)
                    : ZColors.blush,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 19, color: fg),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: ZType.ui(
                      size: 14.5,
                      weight: FontWeight.w700,
                      color: danger ? ZColors.danger : ZColors.ink,
                    ),
                  ),
                  if (subtitle != null)
                    Text(
                      subtitle!,
                      style: ZType.ui(size: 12.5, color: ZColors.muted),
                    ),
                ],
              ),
            ),
            if (trailing != null)
              trailing!
            else if (onTap != null)
              const Icon(Icons.chevron_right_rounded, color: ZColors.muted),
          ],
        ),
      ),
    );
  }
}

/// Sticky bottom area with the main action (white, top border).
class GahzaBottomBar extends StatelessWidget {
  const GahzaBottomBar({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    decoration: const BoxDecoration(
      color: Colors.white,
      border: Border(top: BorderSide(color: ZColors.line)),
    ),
    child: SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
        child: child,
      ),
    ),
  );
}

/// Full-width rosewood button, 56 high, with a spinner while [busy].
class GahzaPrimaryButton extends StatelessWidget {
  const GahzaPrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.busy = false,
    this.busyLabel,
  });
  final String label;
  final VoidCallback? onPressed;
  final bool busy;
  final String? busyLabel;

  @override
  Widget build(BuildContext context) => FilledButton(
    onPressed: busy ? null : onPressed,
    style: FilledButton.styleFrom(
      minimumSize: const Size.fromHeight(56),
      backgroundColor: ZColors.rosewood,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    child: busy
        ? Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2.4,
                  color: Colors.white,
                ),
              ),
              if (busyLabel != null) ...[
                const SizedBox(width: 12),
                Text(
                  busyLabel!,
                  style: ZType.ui(
                    size: 15,
                    weight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ],
            ],
          )
        : Text(
            label,
            style: ZType.ui(
              size: 15,
              weight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
  );
}

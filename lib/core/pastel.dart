import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'app_theme.dart';

class BrandHeader extends StatelessWidget {
  const BrandHeader({super.key, this.actions = const [], this.title = 'Lega'});
  final String title;
  final List<Widget> actions;
  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Wrap(
          spacing: 8,
          runSpacing: 5,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (title == 'Lega')
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [AppColors.safePill, AppColors.infoSurface],
                  ),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppColors.mintBorder),
                ),
                child: const Icon(
                  Icons.eco_rounded,
                  color: AppColors.safe,
                  size: 21,
                ),
              ),
            Text(
              title,
              style: Theme.of(context).textTheme.headlineSmall!.copyWith(
                fontSize: title == 'Lega' ? 20 : 24,
              ),
            ),
            const StatusPill('100% Offline'),
          ],
        ),
      ),
      ...actions,
    ],
  );
}

class StatusPill extends StatelessWidget {
  const StatusPill(this.label, {super.key, this.caution = false, this.icon});
  final String label;
  final bool caution;
  final IconData? icon;
  @override
  Widget build(BuildContext context) {
    final color = caution ? const Color(0xFF92400E) : const Color(0xFF047857);
    return Container(
      decoration: BoxDecoration(
        color: caution ? AppColors.peach : AppColors.safePill,
        borderRadius: BorderRadius.circular(32),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      child: Wrap(
        spacing: 5,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          if (icon != null) Icon(icon, color: color, size: 15),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              color: color,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class Panel extends StatelessWidget {
  const Panel({
    super.key,
    required this.child,
    this.color = AppColors.surface,
    this.border = AppColors.border,
    this.hero = false,
    this.padding = 14,
    this.radius = 20,
    this.gradient,
  });
  final Widget child;
  final Color color, border;
  final bool hero;
  final double padding, radius;
  final Gradient? gradient;
  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: EdgeInsets.all(padding),
    decoration: BoxDecoration(
      color: color,
      gradient: hero ? AppColors.results : gradient,
      border: Border.all(color: hero ? AppColors.heroBlue : border),
      borderRadius: BorderRadius.circular(hero ? 22 : radius),
      boxShadow: const [
        BoxShadow(
          color: Color(0x0A0F172A),
          blurRadius: 10,
          offset: Offset(0, 2),
        ),
      ],
    ),
    child: child,
  );
}

enum CategoryStyle {
  duplicate(Icons.copy_rounded, 0xffe0f7ff, 0xffbae6fd, 0xff0284c7),
  similar(Icons.collections_rounded, 0xffdcfce7, 0xffbbf7d0, 0xff059669),
  screenshot(Icons.screenshot_rounded, 0xffefeaff, 0xffddd6fe, 0xff7c3aed),
  receipt(Icons.receipt_long_rounded, 0xffffedd5, 0xfffed7aa, 0xffea580c),
  large(Icons.folder_zip_rounded, 0xfffce7f3, 0xfffbcfe8, 0xffdb2777),
  document(Icons.description_rounded, 0xffe0f2fe, 0xffbae6fd, 0xff0284c7);

  const CategoryStyle(this.icon, this.fill, this.stroke, this.ink);
  final IconData icon;
  final int fill, stroke, ink;
}

class CategoryCard extends StatelessWidget {
  const CategoryCard(
    this.style,
    this.title,
    this.details, {
    super.key,
    this.onTap,
    this.review = false,
  });
  final CategoryStyle style;
  final String title;
  final List<String> details;
  final VoidCallback? onTap;
  final bool review;
  @override
  Widget build(BuildContext context) => Material(
    color: Color(style.fill),
    shape: RoundedRectangleBorder(
      side: BorderSide(color: Color(style.stroke)),
      borderRadius: BorderRadius.circular(20),
    ),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 17,
                  backgroundColor: Colors.white,
                  child: Icon(style.icon, size: 19, color: Color(style.ink)),
                ),
                const Spacer(),
                if (onTap != null)
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 18,
                    color: Color(style.ink),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              title,
              style: Theme.of(
                context,
              ).textTheme.titleMedium!.copyWith(fontSize: 15),
            ),
            for (final line in details)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  line,
                  style: Theme.of(
                    context,
                  ).textTheme.labelMedium!.copyWith(fontSize: 12),
                ),
              ),
            if (review && onTap != null)
              const Align(
                alignment: Alignment.centerRight,
                child: Text(
                  'Tinjau →',
                  style: TextStyle(
                    color: AppColors.infoText,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

class CategoryGrid extends StatelessWidget {
  const CategoryGrid(this.children, {super.key});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final columns =
          box.maxWidth < 300 || MediaQuery.textScalerOf(context).scale(16) > 20
          ? 1
          : 2;
      return Column(
        children: [
          for (int i = 0; i < children.length; i += columns) ...[
            if (i != 0) const SizedBox(height: 10),
            if (columns == 1)
              children[i]
            else
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: children[i]),
                    const SizedBox(width: 10),
                    Expanded(
                      child: i + 1 < children.length
                          ? children[i + 1]
                          : const SizedBox.shrink(),
                    ),
                  ],
                ),
              ),
          ],
        ],
      );
    },
  );
}

class SettingsRow extends StatelessWidget {
  const SettingsRow(
    this.icon,
    this.label, {
    super.key,
    this.subtitle,
    this.onTap,
    this.trailing,
    this.tint = AppColors.teal,
  });
  final IconData icon;
  final String label;
  final String? subtitle;
  final VoidCallback? onTap;
  final Widget? trailing;
  final Color tint;
  @override
  Widget build(BuildContext context) => Material(
    color: Colors.transparent,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: tint.withValues(alpha: .10),
                borderRadius: BorderRadius.circular(11),
              ),
              child: Icon(icon, color: tint, size: 19),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: Theme.of(context).textTheme.titleSmall!.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (subtitle != null)
                    Text(
                      subtitle!,
                      style: Theme.of(context).textTheme.labelMedium,
                    ),
                ],
              ),
            ),
            if (trailing != null)
              trailing!
            else if (onTap != null)
              const Icon(
                Icons.chevron_right_rounded,
                size: 19,
                color: AppColors.textSecondary,
              ),
          ],
        ),
      ),
    ),
  );
}

class ScanBanner extends StatelessWidget {
  const ScanBanner({
    super.key,
    required this.title,
    required this.detail,
    required this.paused,
    required this.action,
  });
  final String title, detail;
  final bool paused;
  final Widget action;
  @override
  Widget build(BuildContext context) => Panel(
    padding: 10,
    color: paused ? AppColors.cautionSurface : AppColors.safeSurface,
    border: paused ? const Color(0xFFFDE68A) : AppColors.mintBorder,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(
              paused ? Icons.pause_circle : Icons.circle,
              size: paused ? 18 : 10,
              color: paused ? AppColors.caution : AppColors.teal,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(title, style: Theme.of(context).textTheme.titleSmall),
            ),
          ],
        ),
        if (detail.isNotEmpty)
          Text(detail, style: Theme.of(context).textTheme.labelMedium),
        Align(alignment: Alignment.centerRight, child: action),
      ],
    ),
  );
}

class LayerArt extends StatelessWidget {
  const LayerArt({super.key, this.scanning = false, this.paused = false});
  final bool scanning, paused;
  static const welcome = [
    '1_bg_blob_dan_daun',
    '4_folder',
    '2_ponsel',
    '3_kartu_foto',
  ];
  static const scan = [
    '1_bg_radar_dan_jam',
    '2_foto_film_dan_folder',
    '3_kaca_pembesar',
    '4_target_scan',
  ];
  @override
  Widget build(BuildContext context) {
    final folder = scanning ? '02_Pemindaian' : '01_Selamat_Datang';
    final size = scanning ? 162.0 : 214.0;
    final decode = (MediaQuery.devicePixelRatioOf(context) * size).ceil().clamp(
      1,
      640,
    );
    final still = paused || MediaQuery.disableAnimationsOf(context);
    return SizedBox.square(
      dimension: size,
      child: Stack(
        fit: StackFit.expand,
        children: [
          for (final (index, name) in (scanning ? scan : welcome).indexed)
            TweenAnimationBuilder<double>(
              key: ValueKey((index, scanning, still)),
              tween: Tween(begin: still ? 1 : 0, end: 1),
              duration: still
                  ? Duration.zero
                  : Duration(milliseconds: 460 + index * 140),
              builder: (context, t, child) {
                final wave = math.sin(t * math.pi);
                return Transform.translate(
                  offset: Offset(
                    scanning && index == 2 ? 4 * wave : 0,
                    -(2 + index) * wave,
                  ),
                  child: Transform.scale(
                    scale: index == 2 ? .92 + .08 * t : 1,
                    child: child,
                  ),
                );
              },
              child: Image.asset(
                'assets/$folder/layer_$name.png',
                cacheWidth: decode,
                fit: BoxFit.contain,
                excludeFromSemantics: true,
              ),
            ),
        ],
      ),
    );
  }
}

class ScanVisual extends StatelessWidget {
  const ScanVisual({
    super.key,
    required this.value,
    required this.paused,
    this.processed = 0,
  });
  final int processed;
  final double? value;
  final bool paused;
  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context) || paused;
    return Center(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          children: [
            SizedBox.square(
              dimension: 152,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Positioned.fill(
                    child: _ProgressArc(
                      value: value,
                      processed: processed,
                      still: still,
                    ),
                  ),
                  SizedBox(
                    width: 116,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        paused
                            ? 'Dijeda'
                            : value == null
                            ? 'Memindai'
                            : '${(value! * 100).floor()}%',
                        style: TextStyle(
                          fontSize: value == null || paused ? 19 : 32,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            LayerArt(scanning: true, paused: paused),
          ],
        ),
      ),
    );
  }
}

class _ProgressArc extends StatefulWidget {
  const _ProgressArc({
    required this.value,
    required this.processed,
    required this.still,
  });
  final double? value;
  final int processed;
  final bool still;
  @override
  State<_ProgressArc> createState() => _ProgressArcState();
}

class _ProgressArcState extends State<_ProgressArc> {
  double turns = 1;
  @override
  void didUpdateWidget(_ProgressArc oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Move the unknown-total arc only when another real batch arrives.
    if (!widget.still &&
        widget.value == null &&
        widget.processed != oldWidget.processed)
      turns += .25;
  }

  @override
  Widget build(BuildContext context) {
    final target = widget.value ?? turns;
    return TweenAnimationBuilder<double>(
      key: ValueKey((widget.still, widget.value == null)),
      tween: Tween(
        begin: widget.still
            ? target
            : widget.value == null
            ? target - 1
            : 0,
        end: target,
      ),
      duration: widget.still
          ? Duration.zero
          : const Duration(milliseconds: 350),
      builder: (_, v, __) =>
          CustomPaint(painter: _Ring(widget.value == null ? null : v, v)),
    );
  }
}

class _Ring extends CustomPainter {
  _Ring(this.value, this.turn);
  final double? value;
  final double turn;
  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(10);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 10
      ..strokeCap = StrokeCap.round
      ..color = AppColors.border;
    canvas.drawOval(rect, p);
    p.shader = const LinearGradient(
      colors: [Color(0xFF34D399), Color(0xFF38BDF8)],
    ).createShader(rect);
    canvas.drawArc(
      rect,
      -math.pi / 2 + (value == null ? turn * 2 * math.pi : 0),
      2 * math.pi * (value ?? .23),
      false,
      p,
    );
  }

  @override
  bool shouldRepaint(_Ring old) => old.turn != turn || old.value != value;
}

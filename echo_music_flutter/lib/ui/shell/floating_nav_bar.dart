import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../components/glass_surface.dart';

/// iOS-26-style floating pill navigation bar with a standalone circular
/// search tab (port of `AppFloatingNavBar` / `FloatingNavigationToolbar`).
///
/// [collapseProgress] morphs the bar into a single 64dp circle on the left
/// that shows only the active tab (0 = full bar, 1 = collapsed); tapping the
/// circle calls [onExpand] (pass it only while the bar is collapsed).
class FloatingNavBar extends StatelessWidget {
  final int currentIndex;
  final ValueChanged<int> onTap;
  final VoidCallback onSearch;
  final bool searchSelected;
  final double collapseProgress;
  final VoidCallback? onExpand;

  const FloatingNavBar({
    super.key,
    required this.currentIndex,
    required this.onTap,
    required this.onSearch,
    this.searchSelected = false,
    this.collapseProgress = 0,
    this.onExpand,
  });

  static const double height = 64;
  static const double _searchGap = 10;

  static const items = [
    (Icons.home_outlined, Icons.home_rounded, 'Home'),
    (Icons.explore_outlined, Icons.explore_rounded, 'Explore'),
    (Icons.library_music_outlined, Icons.library_music_rounded, 'Library'),
  ];

  IconData get _activeIcon => searchSelected
      ? Icons.search_rounded
      : items[currentIndex.clamp(0, items.length - 1)].$2;

  String get _activeLabel => searchSelected
      ? 'Search'
      : items[currentIndex.clamp(0, items.length - 1)].$3;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final p = collapseProgress.clamp(0.0, 1.0);
    final morphing = p > 0;

    // One tree for every state, so nothing is rebuilt (and the selected
    // tab's highlight does not replay) when the bar starts or ends a morph:
    // the pill shrinks to a circle on the left while its tabs fade out and
    // the active tab's icon fades in; the search circle follows the pill's
    // edge and fades away.
    return LayoutBuilder(
      builder: (context, constraints) {
        final pillFull = (constraints.maxWidth - _searchGap - height).clamp(
          height,
          double.infinity,
        );
        final pillWidth = pillFull + (height - pillFull) * p;
        final expandedAlpha = (1 - p * 2.2).clamp(0.0, 1.0);
        final collapsedAlpha = ((p - 0.35) / 0.65).clamp(0.0, 1.0);
        return SizedBox(
          height: height,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                width: pillWidth,
                child: GlassSurface(
                  radius: 32,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (expandedAlpha > 0)
                        IgnorePointer(
                          key: const ValueKey('tabs'),
                          ignoring: morphing,
                          child: Opacity(
                            opacity: expandedAlpha,
                            child: OverflowBox(
                              alignment: Alignment.centerLeft,
                              minWidth: pillFull - 2,
                              maxWidth: pillFull - 2,
                              child: _PrimaryTabs(
                                selectedIndex: searchSelected
                                    ? null
                                    : currentIndex,
                                onTap: onTap,
                              ),
                            ),
                          ),
                        ),
                      if (collapsedAlpha > 0.01)
                        Opacity(
                          key: const ValueKey('active'),
                          opacity: collapsedAlpha,
                          child: Transform.scale(
                            scale: 0.78 + 0.22 * collapsedAlpha,
                            child: Semantics(
                              button: true,
                              label: '$_activeLabel, show navigation',
                              excludeSemantics: true,
                              child: InkWell(
                                // Only the collapsed circle takes the tap,
                                // so the hidden tabs never get it.
                                onTap: onExpand,
                                customBorder: const CircleBorder(),
                                child: Center(
                                  child: Icon(
                                    _activeIcon,
                                    size: 24,
                                    color: scheme.onSurface,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              if (expandedAlpha > 0)
                Positioned(
                  left: pillWidth + _searchGap * (1 - p),
                  top: 0,
                  child: IgnorePointer(
                    ignoring: morphing,
                    child: Opacity(
                      opacity: expandedAlpha,
                      child: _searchButton(context, scheme),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _searchButton(BuildContext context, ColorScheme scheme) =>
      GlassSurface(
        radius: 32,
        child: SizedBox(
          width: height - 2,
          height: height - 2,
          child: Stack(
            fit: StackFit.expand,
            children: [
              IgnorePointer(
                child: AnimatedOpacity(
                  duration: EchoTheme.motionDuration(context),
                  opacity: searchSelected ? 1 : 0,
                  child: Padding(
                    padding: const EdgeInsets.all(5),
                    child: DecoratedBox(decoration: scheme.glassSelection),
                  ),
                ),
              ),
              Semantics(
                button: true,
                label: 'Search',
                selected: searchSelected,
                onTap: onSearch,
                excludeSemantics: true,
                child: InkWell(
                  onTap: onSearch,
                  customBorder: const CircleBorder(),
                  splashFactory: NoSplash.splashFactory,
                  highlightColor: Colors.transparent,
                  child: Icon(
                    Icons.search_rounded,
                    size: 26,
                    color: searchSelected
                        ? scheme.onPrimaryContainer
                        : scheme.onSurface,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
}

class _PrimaryTabs extends StatefulWidget {
  final int? selectedIndex;
  final ValueChanged<int> onTap;

  const _PrimaryTabs({required this.selectedIndex, required this.onTap});

  @override
  State<_PrimaryTabs> createState() => _PrimaryTabsState();
}

class _PrimaryTabsState extends State<_PrimaryTabs> {
  late int _lastSelectedIndex = widget.selectedIndex ?? 0;
  double? _dragIndex;

  @override
  void didUpdateWidget(covariant _PrimaryTabs oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selectedIndex case final index?) {
      _lastSelectedIndex = index;
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final duration = EchoTheme.motionDuration(context);
    final isRtl = Directionality.of(context) == TextDirection.rtl;
    final items = FloatingNavBar.items;
    final position = _dragIndex ?? _lastSelectedIndex.toDouble();

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final tabWidth = width / items.length;

        void updateDrag(Offset offset) {
          final x = isRtl ? width - offset.dx : offset.dx;
          setState(() {
            _dragIndex = (x / tabWidth - 0.5).clamp(0.0, items.length - 1.0);
          });
        }

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onHorizontalDragStart: (details) => updateDrag(details.localPosition),
          onHorizontalDragUpdate: (details) =>
              updateDrag(details.localPosition),
          onHorizontalDragCancel: () => setState(() => _dragIndex = null),
          onHorizontalDragEnd: (_) {
            final index = _dragIndex?.round();
            setState(() => _dragIndex = null);
            if (index != null && index != widget.selectedIndex) {
              widget.onTap(index);
            }
          },
          child: Stack(
            fit: StackFit.expand,
            children: [
              IgnorePointer(
                child: AnimatedOpacity(
                  duration: duration,
                  opacity: widget.selectedIndex != null || _dragIndex != null
                      ? 1
                      : 0,
                  child: AnimatedAlign(
                    duration: _dragIndex == null ? duration : Duration.zero,
                    curve: Curves.easeOutCubic,
                    alignment: AlignmentDirectional(
                      2 * position / (items.length - 1) - 1,
                      0,
                    ),
                    child: SizedBox(
                      width: tabWidth,
                      height: double.infinity,
                      child: Padding(
                        padding: const EdgeInsets.all(5),
                        child: DecoratedBox(
                          key: const ValueKey('nav-selection'),
                          decoration: scheme.glassSelection,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Row(
                children: [
                  for (final (i, item) in items.indexed)
                    Expanded(
                      child: _NavItem(
                        icon: item.$1,
                        activeIcon: item.$2,
                        label: item.$3,
                        selected: widget.selectedIndex == i,
                        onTap: () => widget.onTap(i),
                      ),
                    ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

class _NavItem extends StatelessWidget {
  final IconData icon;
  final IconData activeIcon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _NavItem({
    required this.icon,
    required this.activeIcon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final color = selected
        ? scheme.onPrimaryContainer
        : scheme.onSurfaceVariant;
    return Semantics(
      button: true,
      label: label,
      selected: selected,
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(32),
        splashFactory: NoSplash.splashFactory,
        highlightColor: Colors.transparent,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 7),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(selected ? activeIcon : icon, color: color, size: 22),
              if (selected) ...[
                const SizedBox(width: 5),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: color,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

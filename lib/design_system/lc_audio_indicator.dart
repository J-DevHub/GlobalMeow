import 'dart:async';
import 'package:material_ui/material_ui.dart';
import '../services/audio_service.dart';
import 'theme.dart';

/// Displays an idle icon, a compact loading spinner while synthesizing, or an
/// animated volume-wave speaker icon while playing audio for [playbackKey].
class LCAudioIndicator extends StatefulWidget {
  final AudioService audio;
  final String playbackKey;
  final IconData idleIcon;
  final double size;
  final Color? color;
  final Color? activeColor;

  const LCAudioIndicator({
    super.key,
    required this.audio,
    required this.playbackKey,
    this.idleIcon = Icons.volume_up_rounded,
    this.size = 18,
    this.color,
    this.activeColor,
  });

  @override
  State<LCAudioIndicator> createState() => _LCAudioIndicatorState();
}

class _LCAudioIndicatorState extends State<LCAudioIndicator> {
  static const List<IconData> _waveIcons = [
    Icons.volume_mute_rounded,
    Icons.volume_down_rounded,
    Icons.volume_up_rounded,
  ];

  Timer? _waveTimer;
  int _waveFrame = 2;

  void _syncTimer(bool playing) {
    if (playing) {
      _waveTimer ??= Timer.periodic(const Duration(milliseconds: 240), (_) {
        if (!mounted) return;
        setState(() => _waveFrame = (_waveFrame + 1) % _waveIcons.length);
      });
    } else {
      _waveTimer?.cancel();
      _waveTimer = null;
      _waveFrame = 2;
    }
  }

  @override
  void dispose() {
    _waveTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = GlobalMeowPalette.of(context);
    return ValueListenableBuilder<AudioPlaybackState>(
      valueListenable: widget.audio.playbackState,
      builder: (context, st, _) {
        final loading = st.isLoadingFor(widget.playbackKey);
        final playing = st.isPlayingFor(widget.playbackKey);
        _syncTimer(playing);

        final resolvedColor = (loading || playing)
            ? (widget.activeColor ?? p.primary)
            : (widget.color ?? p.textSecondary);

        if (loading) {
          return SizedBox(
            width: widget.size,
            height: widget.size,
            child: Padding(
              padding: const EdgeInsets.all(2),
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: resolvedColor,
              ),
            ),
          );
        }

        if (playing) {
          return AnimatedScale(
            scale: _waveFrame == 2 ? 1.14 : 0.96,
            duration: const Duration(milliseconds: 180),
            child: Icon(
              _waveIcons[_waveFrame],
              size: widget.size,
              color: resolvedColor,
            ),
          );
        }

        return Icon(
          widget.idleIcon,
          size: widget.size,
          color: resolvedColor,
        );
      },
    );
  }
}

/// Interactive audio chip with zero initial bias and live loading/playing highlight.
class LCAudioChip extends StatelessWidget {
  final AudioService audio;
  final String playbackKey;
  final String label;
  final VoidCallback onTap;
  final EdgeInsetsGeometry? padding;

  const LCAudioChip({
    super.key,
    required this.audio,
    required this.playbackKey,
    required this.label,
    required this.onTap,
    this.padding,
  });

  @override
  Widget build(BuildContext context) {
    final p = GlobalMeowPalette.of(context);
    return ValueListenableBuilder<AudioPlaybackState>(
      valueListenable: audio.playbackState,
      builder: (context, st, _) {
        final active = st.isActiveFor(playbackKey);
        return GestureDetector(
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: padding ??
                const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: active ? p.primary : p.surfaceAlt,
              borderRadius: BorderRadius.circular(GlobalMeowRadii.pill),
              border: Border.all(
                color: active ? p.primary : p.border,
                width: 1,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                LCAudioIndicator(
                  audio: audio,
                  playbackKey: playbackKey,
                  size: 16,
                  color: p.textSecondary,
                  activeColor: Colors.white,
                ),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: active ? Colors.white : p.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Circular audio button with live loading spinner & animated speaker icon.
class LCAudioIconButton extends StatelessWidget {
  final AudioService audio;
  final String playbackKey;
  final VoidCallback onPressed;
  final IconData idleIcon;
  final double size;
  final Color? backgroundColor;
  final Color? iconColor;
  final String? tooltip;

  const LCAudioIconButton({
    super.key,
    required this.audio,
    required this.playbackKey,
    required this.onPressed,
    this.idleIcon = Icons.volume_up_rounded,
    this.size = 40,
    this.backgroundColor,
    this.iconColor,
    this.tooltip,
  });

  @override
  Widget build(BuildContext context) {
    final p = GlobalMeowPalette.of(context);
    return ValueListenableBuilder<AudioPlaybackState>(
      valueListenable: audio.playbackState,
      builder: (context, st, _) {
        final active = st.isActiveFor(playbackKey);
        final bg = active
            ? p.primary
            : (backgroundColor ?? p.surfaceAlt);
        final fg = active
            ? Colors.white
            : (iconColor ?? p.textSecondary);

        final btn = GestureDetector(
          onTap: onPressed,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            width: size,
            height: size,
            decoration: BoxDecoration(
              color: bg,
              shape: BoxShape.circle,
              border: Border.all(
                color: active ? p.primary : p.border.withValues(alpha: 0.7),
                width: 1,
              ),
            ),
            child: Center(
              child: LCAudioIndicator(
                audio: audio,
                playbackKey: playbackKey,
                idleIcon: idleIcon,
                size: size * 0.48,
                color: fg,
                activeColor: Colors.white,
              ),
            ),
          ),
        );

        if (tooltip != null && tooltip!.isNotEmpty) {
          return Tooltip(message: tooltip!, child: btn);
        }
        return btn;
      },
    );
  }
}

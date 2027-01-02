import 'dart:async';
import 'dart:math' as math;

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../../../app/theme/fleet_theme.dart';
import '../../../core/widgets/ui.dart';

/// Opening welcome screen that plays the FleetLoad 3D animated truck journey
/// video at an accelerated pace, then seamlessly reveals the full-red screen
/// with the white FleetLoad logo from above, "Selamat datang" from the left,
/// and the Login button.
class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key});

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen>
    with SingleTickerProviderStateMixin {
  static const double _playbackSpeed = 1.8;

  VideoPlayerController? _video;
  bool _videoReady = false;
  bool _revealStarted = false;
  bool _started = false;
  Timer? _safetyTimer;

  late final AnimationController _revealController;
  late final Animation<double> _videoFadeOut;
  late final Animation<double> _logoAnim;
  late final Animation<double> _welcomeAnim;
  late final Animation<double> _ctaAnim;

  @override
  void initState() {
    super.initState();
    _revealController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1150),
    );
    _videoFadeOut = CurvedAnimation(
      parent: _revealController,
      curve: const Interval(0.0, 0.35, curve: Curves.easeOut),
    );
    _logoAnim = CurvedAnimation(
      parent: _revealController,
      curve: const Interval(0.18, 0.62, curve: Curves.easeOutCubic),
    );
    _welcomeAnim = CurvedAnimation(
      parent: _revealController,
      curve: const Interval(0.35, 0.78, curve: Curves.easeOutCubic),
    );
    _ctaAnim = CurvedAnimation(
      parent: _revealController,
      curve: const Interval(0.58, 1.0, curve: Curves.easeOutCubic),
    );
    _revealController.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        final v = _video;
        if (v != null && v.value.isInitialized && v.value.isPlaying) {
          unawaited(v.pause());
        }
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      _revealStarted = true;
      _revealController.value = 1.0;
    } else {
      unawaited(_initVideo());
    }
  }

  Future<void> _initVideo() async {
    try {
      final controller = VideoPlayerController.asset(
        'assets/videos/fleetload_intro.mp4',
      );
      _video = controller;
      await controller.initialize();
      if (!mounted || _revealStarted) return;
      await controller.setLooping(false);
      await controller.setVolume(0.0);
      await controller.setPlaybackSpeed(_playbackSpeed);
      controller.addListener(_onVideoTick);
      setState(() => _videoReady = true);
      await controller.play();
      // Re-apply playbackSpeed after play() because Chrome may reset it on start.
      if (mounted && !_revealStarted) {
        await controller.setPlaybackSpeed(_playbackSpeed);
      }
      _safetyTimer?.cancel();
      _safetyTimer = Timer(const Duration(milliseconds: 6500), _startReveal);
    } catch (_) {
      _startReveal();
    }
  }

  void _onVideoTick() {
    final v = _video;
    if (v == null || _revealStarted) return;
    final val = v.value;
    if (val.hasError) {
      _startReveal();
      return;
    }
    if (val.isInitialized && val.duration > Duration.zero) {
      if (val.isCompleted ||
          val.position >= val.duration - const Duration(milliseconds: 300)) {
        _startReveal();
      }
    }
  }

  void _startReveal() {
    if (_revealStarted || !mounted) return;
    _safetyTimer?.cancel();
    _safetyTimer = null;
    setState(() => _revealStarted = true);
    _revealController.forward();
  }

  @override
  void dispose() {
    _safetyTimer?.cancel();
    final v = _video;
    _video = null;
    if (v != null) {
      v.removeListener(_onVideoTick);
      unawaited(v.dispose());
    }
    _revealController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final wide = size.width >= 900;
    final isDesktopVideo = size.width >= 700;
    final text = Theme.of(context).textTheme;

    return Scaffold(
      backgroundColor: FleetColors.red,
      body: AnimatedBuilder(
        animation: _revealController,
        builder: (context, _) {
          final fadeOut = _videoFadeOut.value;
          final showVideoOverlay = !_revealStarted || fadeOut < 1.0;
          final logoV = _logoAnim.value;
          final welcomeV = _welcomeAnim.value;
          final ctaV = _ctaAnim.value;

          return GestureDetector(
            behavior: HitTestBehavior.translucent,
            excludeFromSemantics: true,
            onTap: !_revealStarted ? _startReveal : null,
            child: Stack(
              fit: StackFit.expand,
              children: [
                // Full industrial red welcome surface.
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        Color(0xFFB5332B),
                        FleetColors.red,
                        FleetColors.redDark,
                      ],
                      stops: [0.0, 0.48, 1.0],
                    ),
                  ),
                ),
                // Minimal content: Logo + Selamat datang + Login only.
                SafeArea(
                  child: LayoutBuilder(
                    builder: (context, viewport) => SingleChildScrollView(
                      padding: EdgeInsets.symmetric(
                        horizontal: wide ? FleetSpace.xxl : 28,
                        vertical: 32,
                      ),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          minHeight: math.max(0, viewport.maxHeight - 64),
                        ),
                        child: Center(
                          child: ContentWidth(
                            maxWidth: 460,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Align(
                                  alignment: Alignment.centerLeft,
                                  child: Opacity(
                                    opacity: logoV,
                                    child: Transform.translate(
                                      offset: Offset(0, -54 * (1 - logoV)),
                                      child: ColorFiltered(
                                        colorFilter: const ColorFilter.mode(
                                          Colors.white,
                                          BlendMode.srcIn,
                                        ),
                                        child: Brand(height: wide ? 44 : 40),
                                      ),
                                    ),
                                  ),
                                ),
                                SizedBox(height: wide ? 44 : 38),
                                Opacity(
                                  opacity: welcomeV,
                                  child: Transform.translate(
                                    offset: Offset(-64 * (1 - welcomeV), 0),
                                    child: Text(
                                      'Selamat datang',
                                      style: text.headlineLarge?.copyWith(
                                        fontSize: wide ? 44 : 38,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: -0.9,
                                        height: 1.08,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                ),
                                SizedBox(height: wide ? 40 : 36),
                                Opacity(
                                  opacity: ctaV,
                                  child: Transform.translate(
                                    offset: Offset(0, 24 * (1 - ctaV)),
                                    child: SizedBox(
                                      height: 54,
                                      child: FilledButton(
                                        onPressed: () => context.go('/masuk'),
                                        style: FilledButton.styleFrom(
                                          backgroundColor: Colors.white,
                                          foregroundColor: FleetColors.redDark,
                                          shape: RoundedRectangleBorder(
                                            borderRadius: FleetRadius.control,
                                          ),
                                        ),
                                        child: const Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            Text(
                                              'Login',
                                              style: TextStyle(
                                                fontSize: 16,
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                            SizedBox(width: 8),
                                            Icon(
                                              Icons.arrow_forward_rounded,
                                              size: 20,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                // Sped-up opening video overlay fading seamlessly into full red.
                if (showVideoOverlay)
                  IgnorePointer(
                    child: Opacity(
                      key: const ValueKey('fleetload-opening-video'),
                      opacity: (1.0 - fadeOut).clamp(0.0, 1.0),
                      child: DecoratedBox(
                        decoration: const BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              Color(0xFFB5332B),
                              FleetColors.red,
                              FleetColors.redDark,
                            ],
                          ),
                        ),
                        child: _videoReady && _video != null
                            ? _buildVideoSurface(_video!, isDesktopVideo)
                            : const SizedBox.expand(),
                      ),
                    ),
                  ),
                // Skip pill shown only while video is playing.
                if (!_revealStarted)
                  SafeArea(
                    child: Align(
                      alignment: Alignment.topRight,
                      child: Padding(
                        padding: const EdgeInsets.only(top: 12, right: 16),
                        child: TextButton(
                          onPressed: _startReveal,
                          style: TextButton.styleFrom(
                            foregroundColor: Colors.white.withValues(
                              alpha: 0.92,
                            ),
                            backgroundColor: Colors.black.withValues(
                              alpha: 0.30,
                            ),
                            minimumSize: const Size(64, 48),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 10,
                            ),
                            shape: const StadiumBorder(),
                          ),
                          child: const Text('Lewati'),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildVideoSurface(VideoPlayerController video, bool isDesktopVideo) {
    final vSize = video.value.size;
    final hasSize = vSize.width > 0 && vSize.height > 0;
    if (!hasSize) return const SizedBox.expand();

    if (isDesktopVideo) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 24),
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(28),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x40000000),
                  blurRadius: 36,
                  offset: Offset(0, 14),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(28),
              child: AspectRatio(
                aspectRatio: vSize.width / vSize.height,
                child: VideoPlayer(video),
              ),
            ),
          ),
        ),
      );
    }

    return SizedBox.expand(
      child: FittedBox(
        fit: BoxFit.cover,
        child: SizedBox(
          width: vSize.width,
          height: vSize.height,
          child: VideoPlayer(video),
        ),
      ),
    );
  }
}

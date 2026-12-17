import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

import '../services/app_nav.dart';
import '../services/drive_tracker.dart';
import 'dash_card.dart';

const youtubeHome = 'https://m.youtube.com/';

/// Pages the card may show. Anything else (ads, "open in app" links) stays
/// closed, so the card never turns into a general web browser.
bool youtubeAllows(String url) {
  final u = Uri.tryParse(url);
  if (u == null) return false;
  if (url == 'about:blank') return true;
  if (u.scheme != 'https') return false;
  const sites = ['youtube.com', 'youtu.be', 'google.com'];
  return sites.any((s) => u.host == s || u.host.endsWith('.$s'));
}

/// [url] set to carry on from [seconds] when it is a video.
String youtubeResume(String url, double seconds) {
  final u = Uri.tryParse(url);
  if (u == null || u.path != '/watch' || seconds < 1) return url;
  return u
      .replace(
        queryParameters: {...u.queryParameters, 't': '${seconds.floor()}s'},
      )
      .toString();
}

/// An open YouTube page. Tests put their own in [YoutubeCard.opener].
abstract class YoutubePage {
  Widget get view;

  /// True when the page could not be loaded.
  ValueListenable<bool> get failed;
  Future<void> back();

  /// Stops picture and sound. Returns the address to carry on from.
  Future<String?> close();
}

/// YouTube on the home screen. It only loads when tapped, and closes when the
/// car moves or another app opens: a video page is heavy for a head unit and
/// must not be in the driver's view.
class YoutubeCard extends StatefulWidget {
  const YoutubeCard({super.key});

  /// Video is hidden from this speed on.
  static const movingKmh = 5.0;

  /// A page is open, so the screensaver should stay away.
  static bool get isOpen => _open > 0;
  static int _open = 0;

  @visibleForTesting
  static Future<YoutubePage> Function(String url) opener = _WebPage.open;

  @override
  State<YoutubeCard> createState() => _YoutubeCardState();
}

class _YoutubeCardState extends State<YoutubeCard> with WidgetsBindingObserver {
  YoutubePage? _page;
  String _url = youtubeHome;
  bool _opening = false;
  bool _unavailable = false;
  late bool _moving = _isMoving;

  bool get _isMoving => DriveTracker.instance.speedKmh >= YoutubeCard.movingKmh;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    DriveTracker.instance.addListener(_onDrive);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    DriveTracker.instance.removeListener(_onDrive);
    _close(rebuild: false);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) _close();
  }

  void _onDrive() {
    if (_moving == _isMoving) return;
    setState(() => _moving = _isMoving);
    if (_moving) _close();
  }

  Future<void> _start() async {
    if (_opening || _page != null || _moving) return;
    setState(() {
      _opening = true;
      _unavailable = false;
    });
    YoutubePage? page;
    try {
      page = await YoutubeCard.opener(_url);
    } catch (_) {
      // No WebView on this head unit, or it is switched off.
    }
    final state = WidgetsBinding.instance.lifecycleState;
    if (!mounted || _moving || state == AppLifecycleState.paused) {
      unawaited(page?.close());
      if (mounted) setState(() => _opening = false);
      return;
    }
    if (page != null) YoutubeCard._open++;
    setState(() {
      _opening = false;
      _page = page;
      _unavailable = page == null;
    });
  }

  /// [forget] starts from YouTube's front page next time.
  void _close({bool rebuild = true, bool forget = false}) {
    final page = _page;
    if (page == null) return;
    _page = null;
    YoutubeCard._open--;
    page.close().then((url) {
      if (url != null && !forget) _url = url;
    });
    if (forget) _url = youtubeHome;
    if (rebuild && mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final page = _page;
    if (_moving) {
      return const _Message(
        icon: Icons.directions_car_rounded,
        title: 'Video is off while driving',
        text: 'It comes back when the car has stopped',
      );
    }
    if (page == null) {
      return _Message(
        icon: _unavailable
            ? Icons.error_outline_rounded
            : Icons.smart_display_rounded,
        title: _unavailable ? 'YouTube can\'t open here' : 'YouTube',
        text: _unavailable
            ? 'Update "Android System WebView", then tap to try again'
            : _opening
            ? 'Opening…'
            : _url == youtubeHome
            ? 'Tap to watch'
            : 'Tap to carry on watching',
        onTap: _start,
      );
    }
    return DashCard(
      padding: 0,
      child: Column(
        children: [
          SizedBox(
            height: 48,
            child: Row(
              children: [
                IconButton(
                  tooltip: 'Back',
                  icon: const Icon(Icons.arrow_back_rounded),
                  onPressed: page.back,
                ),
                const Expanded(child: CardLabel('YouTube')),
                IconButton(
                  tooltip: 'Close YouTube',
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => _close(forget: true),
                ),
              ],
            ),
          ),
          Expanded(
            child: ValueListenableBuilder(
              valueListenable: page.failed,
              builder: (context, failed, _) => failed
                  ? _Message(
                      icon: Icons.wifi_off_rounded,
                      title: 'YouTube didn\'t load',
                      text: 'Check the internet, then tap to try again',
                      onTap: () {
                        _close();
                        _start();
                      },
                    )
                  : page.view,
            ),
          ),
        ],
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({
    required this.icon,
    required this.title,
    required this.text,
    this.onTap,
  });

  final IconData icon;
  final String title, text;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return DashCard(
      onTap: onTap,
      child: Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 72, color: accent),
              const SizedBox(height: 12),
              Text(
                title,
                style: t.titleLarge?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              Text(
                text,
                style: t.bodyLarge?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// YouTube makes the player as wide as the page, which on a wide, low card
/// leaves the lower half out of sight. This fits the whole video in the card.
/// If YouTube renames these parts, the page simply looks as they made it.
///
/// Going full screen hides the page for a moment while Android swaps views,
/// and YouTube pauses when hidden: a video that was playing carries on.
const _pageScript = """
if (!document.getElementById('fit-card')) {
  const s = document.createElement('style');
  s.id = 'fit-card';
  s.textContent = `
    html.watch-scroll #player-container-id {
      position: fixed !important; top: 0 !important; left: 0 !important;
      width: 100vw !important; height: 100vh !important;
      z-index: 5 !important; background: #000;
    }
    html.watch-scroll #player, html.watch-scroll #movie_player,
    html.watch-scroll .html5-video-container {
      width: 100% !important; height: 100% !important; padding: 0 !important;
    }
    html.watch-scroll #movie_player video {
      width: 100% !important; height: 100% !important;
      top: 0 !important; left: 0 !important; object-fit: contain !important;
    }`;
  document.head.append(s);

  let playedAt = -1e9;
  document.addEventListener('timeupdate', (e) => {
    if (!e.target.paused) playedAt = performance.now();
  }, true);
  document.addEventListener('fullscreenchange', () => {
    const wasPlaying = performance.now() - playedAt < 1000;
    setTimeout(() => {
      const v = document.querySelector('#movie_player video');
      if (wasPlaying && v && v.paused) v.play().catch(() => {});
    }, 400);
  });
}
""";

/// YouTube's own mobile site in Android's WebView.
class _WebPage implements YoutubePage {
  _WebPage._(this._web);

  final WebViewController _web;
  Route<void>? _fullScreen;

  @override
  final ValueNotifier<bool> failed = ValueNotifier(false);

  static Future<YoutubePage> open(String url) async {
    final web = WebViewController();
    final page = _WebPage._(web);
    await web.setJavaScriptMode(JavaScriptMode.unrestricted);
    await web.setBackgroundColor(Colors.black);
    await web.setNavigationDelegate(
      NavigationDelegate(
        onNavigationRequest: (r) => !r.isMainFrame || youtubeAllows(r.url)
            ? NavigationDecision.navigate
            : NavigationDecision.prevent,
        onPageFinished: (_) =>
            web.runJavaScript(_pageScript).catchError((Object _) {}),
        onWebResourceError: (e) {
          if (e.isForMainFrame ?? false) page.failed.value = true;
        },
      ),
    );
    final platform = web.platform;
    if (platform is AndroidWebViewController) {
      await platform.setCustomWidgetCallbacks(
        onShowCustomWidget: page._showFullScreen,
        onHideCustomWidget: page._hideFullScreen,
      );
    }
    await web.loadRequest(Uri.parse(url));
    return page;
  }

  void _showFullScreen(Widget video, VoidCallback onHidden) {
    final nav = appNavigator.currentState;
    if (nav == null) return onHidden();
    final route = MaterialPageRoute<void>(
      builder: (_) => ColoredBox(color: Colors.black, child: video),
    );
    _fullScreen = route;
    nav.push(route).then((_) {
      if (_fullScreen == route) _fullScreen = null;
      onHidden(); // left with Back or the wheel's Home button
    });
  }

  void _hideFullScreen() {
    final route = _fullScreen;
    _fullScreen = null;
    if (route != null && route.isActive) route.navigator?.removeRoute(route);
  }

  @override
  Widget get view => WebViewWidget(
    controller: _web,
    // The page scrolls; the home screen's swipes stay out of it.
    gestureRecognizers: {Factory(() => EagerGestureRecognizer())},
  );

  @override
  Future<void> back() async {
    if (await _web.canGoBack()) await _web.goBack();
  }

  @override
  Future<String?> close() async {
    // Not straight away: this also runs while the card is being removed.
    scheduleMicrotask(_hideFullScreen);
    String? url;
    try {
      url = await _web.currentUrl();
      final at = await _web
          .runJavaScriptReturningResult(
            '(function(){var v=document.querySelector("video");'
            'if(!v)return 0;v.pause();return v.currentTime||0;})()',
          )
          .timeout(const Duration(seconds: 1));
      if (url != null) {
        url = youtubeResume(url, double.tryParse('$at') ?? 0);
      }
    } catch (_) {}
    // Android only frees the view some time later; an empty page makes sure
    // nothing keeps playing until then.
    try {
      await _web.loadRequest(Uri.parse('about:blank'));
    } catch (_) {}
    return url != null && url != 'about:blank' && youtubeAllows(url)
        ? url
        : null;
  }
}

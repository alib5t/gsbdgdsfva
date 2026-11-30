import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:video_player/video_player.dart';

// ============================================================
//  VİDEO LİSTESİ (otomatik)
//  assets/videos/ klasöründeki tüm .mp4 ve .mov dosyaları
//  uygulama açılırken otomatik bulunur. İsim ve sayı serbest.
// ============================================================
class VideoItem {
  final int id;
  final String asset;
  final String user;
  final String caption;
  final int baseLikes;
  final Color color;
  const VideoItem(this.id, this.asset, this.user, this.caption, this.baseLikes,
      this.color);
}

List<VideoItem> videos = [];

const _users = [
  'otistik.adam', 'enes.batur', 'viralmemess', 'fortnite', 'forrtnite',
  'zero.point.galaxy', 'taizozaki', 'junpei.zaki'
];
const _captions = [
  'V stepped into crowd... #viral',
  'ya rock',
  'japan turning footsteps into electricity...',
  'kiss me',
  'ouiaewfhvjgvjaumsi #uhbinsergvtiuhjyafvgsdw',
  'mukemmel.video..........',
  'random isim',
  'yok ya'
];
const _colors = [
  Color(0xFFFF7A59), Color(0xFF4C8DFF), Color(0xFFB65CFF), Color(0xFF2EC4A6),
  Color(0xFFFF4D8D), Color(0xFFFFB629)
];

Future<void> loadVideos() async {
  final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
  final paths = manifest.listAssets().where((p) {
    final l = p.toLowerCase();
    return l.startsWith('assets/videos/') &&
        (l.endsWith('.mp4') || l.endsWith('.mov'));
  }).toList()
    ..sort();
  videos = [
    for (var i = 0; i < paths.length; i++)
      VideoItem(
        i,
        paths[i],
        _users[i % _users.length],
        _captions[i % _captions.length],
        500 + (i * 937) % 3000,
        _colors[i % _colors.length],
      ),
  ];
}

/// Sonsuz, rastgele sıralı video akışı.
/// Her turda tüm videolar karışık sırayla bir kez gelir, sonra yeni bir
/// karışık tur başlar. Bu yüzden izlenen videolar tekrar tekrar gelir.
class FeedSequence {
  final List<int> _items = [];
  final Random _rng = Random();

  FeedSequence({int? startWith}) {
    if (startWith != null && startWith >= 0 && startWith < videos.length) {
      _items.add(startWith);
    }
  }

  int at(int i) {
    while (_items.length <= i) {
      _extend();
    }
    return _items[i];
  }

  void _extend() {
    final n = videos.length;
    final batch = List<int>.generate(n, (k) => k)..shuffle(_rng);
    if (n > 1 && _items.length == 1) batch.remove(_items[0]);
    if (n > 1 && _items.isNotEmpty && batch.first == _items.last) {
      final t = batch.first;
      batch[0] = batch.last;
      batch[batch.length - 1] = t;
    }
    _items.addAll(batch);
  }
}

const _brandGradient = LinearGradient(
  begin: Alignment.bottomLeft,
  end: Alignment.topRight,
  colors: [Color(0xFFFEDA77), Color(0xFFF58529), Color(0xFFDD2A7B), Color(0xFF8134AF)],
);

// ============================================================
//  UYGULAMA DURUMU (tema + beğeni + kaydetme, cihazda saklanır)
// ============================================================
class AppState extends ChangeNotifier {
  ThemeMode themeMode = ThemeMode.system;
  final Set<int> liked = {};
  final Set<int> saved = {};
  SharedPreferences? _p;

  Future<void> load() async {
    _p = await SharedPreferences.getInstance();
    final t = _p!.getString('theme') ?? 'system';
    themeMode = ThemeMode.values.firstWhere((e) => e.name == t,
        orElse: () => ThemeMode.system);
    liked.addAll((_p!.getStringList('liked') ?? []).map(int.parse));
    saved.addAll((_p!.getStringList('saved') ?? []).map(int.parse));
    notifyListeners();
  }

  void setTheme(ThemeMode m) {
    themeMode = m;
    _p?.setString('theme', m.name);
    notifyListeners();
  }

  void toggleLike(int id, {bool? force}) {
    final want = force ?? !liked.contains(id);
    want ? liked.add(id) : liked.remove(id);
    _p?.setStringList('liked', liked.map((e) => '$e').toList());
    notifyListeners();
  }

  void toggleSave(int id) {
    saved.contains(id) ? saved.remove(id) : saved.add(id);
    _p?.setStringList('saved', saved.map((e) => '$e').toList());
    notifyListeners();
  }
}

final appState = AppState();

// ============================================================
//  GİRİŞ
// ============================================================
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await appState.load();
  await loadVideos();
  runApp(const OtistikVideolarApp());
}

class OtistikVideolarApp extends StatelessWidget {
  const OtistikVideolarApp({super.key});

  ThemeData _theme(Brightness b) {
    final dark = b == Brightness.dark;
    final bg = dark ? Colors.black : Colors.white;
    final fg = dark ? Colors.white : const Color(0xFF111111);
    return ThemeData(
      useMaterial3: true,
      brightness: b,
      scaffoldBackgroundColor: bg,
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xFFDD2A7B),
        brightness: b,
        surface: bg,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: bg,
        foregroundColor: fg,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        systemOverlayStyle:
            dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: bg,
        indicatorColor: Colors.transparent,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysHide,
        iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(
            color: fg, size: s.contains(WidgetState.selected) ? 29 : 26)),
      ),
      dividerColor: dark ? Colors.white12 : Colors.black12,
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appState,
      builder: (_, __) => MaterialApp(
        title: 'Otistik Videolar',
        debugShowCheckedModeBanner: false,
        themeMode: appState.themeMode,
        theme: _theme(Brightness.light),
        darkTheme: _theme(Brightness.dark),
        home: const RootScreen(),
      ),
    );
  }
}

// ============================================================
//  ALT NAVİGASYON
// ============================================================
class RootScreen extends StatefulWidget {
  const RootScreen({super.key});
  @override
  State<RootScreen> createState() => _RootScreenState();
}

class _RootScreenState extends State<RootScreen> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final pages = <Widget>[
      const HomeScreen(),
      const ExploreScreen(),
      const ReelsScreen(),
      const ProfileScreen(),
    ];
    return Scaffold(
      extendBody: _tab == 2,
      body: pages[_tab],
      bottomNavigationBar: Theme(
        data: Theme.of(context).copyWith(
          navigationBarTheme: _tab == 2
              ? Theme.of(context).navigationBarTheme.copyWith(
                    backgroundColor: Colors.black,
                    iconTheme: WidgetStateProperty.resolveWith((s) =>
                        IconThemeData(
                            color: Colors.white,
                            size: s.contains(WidgetState.selected) ? 29 : 26)),
                  )
              : null,
        ),
        child: NavigationBar(
          height: 58,
          selectedIndex: _tab,
          onDestinationSelected: (i) => setState(() => _tab = i),
          destinations: const [
            NavigationDestination(
                icon: Icon(Icons.home_outlined),
                selectedIcon: Icon(Icons.home_filled),
                label: 'Ana Sayfa'),
            NavigationDestination(
                icon: Icon(Icons.search),
                selectedIcon: Icon(Icons.manage_search),
                label: 'Keşfet'),
            NavigationDestination(
                icon: Icon(Icons.play_circle_outline),
                selectedIcon: Icon(Icons.play_circle_fill),
                label: 'Reels'),
            NavigationDestination(
                icon: Icon(Icons.person_outline),
                selectedIcon: Icon(Icons.person),
                label: 'Profil'),
          ],
        ),
      ),
    );
  }
}

// ============================================================
//  ORTAK WIDGET'LAR
// ============================================================
String formatCount(int n) {
  if (n >= 1000000) return '${(n / 1000000).toStringAsFixed(1)} Mn';
  if (n >= 1000) return '${(n / 1000).toStringAsFixed(1)} B';
  return '$n';
}

class GradientRing extends StatelessWidget {
  final double size;
  final Widget child;
  final bool seen;
  const GradientRing(
      {super.key, required this.size, required this.child, this.seen = false});

  @override
  Widget build(BuildContext context) {
    final bg = Theme.of(context).scaffoldBackgroundColor;
    return Container(
      width: size,
      height: size,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: seen ? null : _brandGradient,
        color: seen ? Colors.grey.withOpacity(.5) : null,
      ),
      child: Container(
        decoration: BoxDecoration(shape: BoxShape.circle, color: bg),
        padding: const EdgeInsets.all(2.5),
        child: child,
      ),
    );
  }
}

class Avatar extends StatelessWidget {
  final VideoItem item;
  final double radius;
  const Avatar(this.item, {super.key, this.radius = 20});

  @override
  Widget build(BuildContext context) {
    return CircleAvatar(
      radius: radius,
      backgroundColor: item.color,
      child: Text(item.user[0].toUpperCase(),
          style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
              fontSize: radius * .9)),
    );
  }
}

/// Videonun ilk karesini gösteren küçük resim.
class VideoThumb extends StatefulWidget {
  final VideoItem item;
  const VideoThumb(this.item, {super.key});
  @override
  State<VideoThumb> createState() => _VideoThumbState();
}

class _VideoThumbState extends State<VideoThumb> {
  late final VideoPlayerController _c;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _c = VideoPlayerController.asset(widget.item.asset,
        videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true));
    _c.initialize().then((_) {
      _c.setVolume(0);
      if (mounted) setState(() => _ready = true);
    }).catchError((_) {});
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: widget.item.color.withOpacity(.25),
      child: _ready
          ? ClipRect(
              child: FittedBox(
                fit: BoxFit.cover,
                child: SizedBox(
                    width: _c.value.size.width,
                    height: _c.value.size.height,
                    child: VideoPlayer(_c)),
              ),
            )
          : const Center(
              child: Icon(Icons.videocam_outlined, color: Colors.white54)),
    );
  }
}

void openViewer(BuildContext context, int index) {
  Navigator.of(context).push(MaterialPageRoute(
    builder: (_) => ReelsScreen(initialIndex: index, showBack: true),
  ));
}

// ============================================================
//  ANA SAYFA (hikayeler + gönderi akışı)
// ============================================================
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final FeedSequence _seq = FeedSequence();

  @override
  Widget build(BuildContext context) {
    if (videos.isEmpty) return const _EmptyState();
    return Scaffold(
      appBar: AppBar(
        title: ShaderMask(
          shaderCallback: (r) => _brandGradient.createShader(r),
          child: const Text('Otistik Videolar',
              style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  fontStyle: FontStyle.italic,
                  color: Colors.white)),
        ),
        actions: [
          IconButton(
              onPressed: () {},
              icon: const Icon(Icons.favorite_border_rounded)),
          IconButton(
              onPressed: () {}, icon: const Icon(Icons.send_outlined)),
        ],
      ),
      body: ListenableBuilder(
        listenable: appState,
        builder: (context, _) => ListView.builder(
          itemBuilder: (context, i) {
            if (i == 0) return const _StoriesRow();
            return PostCard(
                key: ValueKey('post_$i'), item: videos[_seq.at(i - 1)]);
          },
        ),
      ),
    );
  }
}

class _StoriesRow extends StatelessWidget {
  const _StoriesRow();

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        SizedBox(
          height: 106,
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            scrollDirection: Axis.horizontal,
            itemCount: videos.length,
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (context, i) {
              final v = videos[i];
              return GestureDetector(
                onTap: () => openViewer(context, i),
                child: Column(
                  children: [
                    GradientRing(
                        size: 74,
                        seen: appState.liked.contains(v.id),
                        child: Avatar(v, radius: 30)),
                    const SizedBox(height: 4),
                    SizedBox(
                      width: 74,
                      child: Text(v.user,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 12)),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
        Divider(height: 1, color: Theme.of(context).dividerColor),
      ],
    );
  }
}

// ============================================================
//  GÖNDERİ KARTI (dokun: oynat/durdur, çift dokun: beğen)
// ============================================================
class PostCard extends StatefulWidget {
  final VideoItem item;
  const PostCard({super.key, required this.item});
  @override
  State<PostCard> createState() => _PostCardState();
}

class _PostCardState extends State<PostCard> {
  static VideoPlayerController? _current;
  late final VideoPlayerController _c;
  bool _ready = false;
  bool _heart = false;

  @override
  void initState() {
    super.initState();
    _c = VideoPlayerController.asset(widget.item.asset)..setLooping(true);
    _c.initialize().then((_) {
      if (mounted) setState(() => _ready = true);
    }).catchError((_) {});
    _c.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    if (_current == _c) _current = null;
    _c.dispose();
    super.dispose();
  }

  void _togglePlay() {
    if (!_ready) return;
    if (_c.value.isPlaying) {
      _c.pause();
    } else {
      if (_current != null && _current != _c) _current!.pause();
      _current = _c;
      _c.play();
    }
  }

  void _doubleTapLike() {
    appState.toggleLike(widget.item.id, force: true);
    setState(() => _heart = true);
    Future.delayed(const Duration(milliseconds: 700), () {
      if (mounted) setState(() => _heart = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final v = widget.item;
    final liked = appState.liked.contains(v.id);
    final saved = appState.saved.contains(v.id);
    final likes = v.baseLikes + (liked ? 1 : 0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
          child: Row(
            children: [
              GradientRing(size: 42, child: Avatar(v, radius: 16)),
              const SizedBox(width: 10),
              Text(v.user, style: const TextStyle(fontWeight: FontWeight.w700)),
              const Spacer(),
              IconButton(onPressed: () {}, icon: const Icon(Icons.more_horiz)),
            ],
          ),
        ),
        GestureDetector(
          onTap: _togglePlay,
          onDoubleTap: _doubleTapLike,
          child: AspectRatio(
            aspectRatio: 4 / 5,
            child: Stack(
              alignment: Alignment.center,
              fit: StackFit.expand,
              children: [
                Container(color: v.color.withOpacity(.25)),
                if (_ready)
                  ClipRect(
                    child: FittedBox(
                      fit: BoxFit.cover,
                      child: SizedBox(
                          width: _c.value.size.width,
                          height: _c.value.size.height,
                          child: VideoPlayer(_c)),
                    ),
                  ),
                if (_ready && !_c.value.isPlaying)
                  Center(
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: const BoxDecoration(
                          color: Colors.black38, shape: BoxShape.circle),
                      child: const Icon(Icons.play_arrow_rounded,
                          color: Colors.white, size: 44),
                    ),
                  ),
                AnimatedScale(
                  scale: _heart ? 1 : .4,
                  duration: const Duration(milliseconds: 250),
                  curve: Curves.elasticOut,
                  child: AnimatedOpacity(
                    opacity: _heart ? 1 : 0,
                    duration: const Duration(milliseconds: 200),
                    child: const Icon(Icons.favorite,
                        color: Colors.white, size: 110, shadows: [
                      Shadow(blurRadius: 24, color: Colors.black54)
                    ]),
                  ),
                ),
                if (_ready)
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: VideoProgressIndicator(_c,
                        allowScrubbing: true,
                        padding: EdgeInsets.zero,
                        colors: const VideoProgressColors(
                            playedColor: Colors.white,
                            bufferedColor: Colors.white24,
                            backgroundColor: Colors.black26)),
                  ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Row(
            children: [
              IconButton(
                onPressed: () => appState.toggleLike(v.id),
                icon: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 200),
                  transitionBuilder: (c, a) =>
                      ScaleTransition(scale: a, child: c),
                  child: Icon(
                    liked ? Icons.favorite : Icons.favorite_border,
                    key: ValueKey(liked),
                    color: liked ? const Color(0xFFFF3040) : null,
                    size: 28,
                  ),
                ),
              ),
              IconButton(
                  onPressed: () {},
                  icon: const Icon(Icons.chat_bubble_outline, size: 26)),
              IconButton(
                  onPressed: () {},
                  icon: const Icon(Icons.send_outlined, size: 26)),
              const Spacer(),
              IconButton(
                onPressed: () => appState.toggleSave(v.id),
                icon: Icon(
                    saved ? Icons.bookmark : Icons.bookmark_border_rounded,
                    size: 28),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Text('${formatCount(likes)} beğenme',
              style: const TextStyle(fontWeight: FontWeight.w700)),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 4, 14, 18),
          child: RichText(
            text: TextSpan(
              style: DefaultTextStyle.of(context).style,
              children: [
                TextSpan(
                    text: '${v.user} ',
                    style: const TextStyle(fontWeight: FontWeight.w700)),
                TextSpan(text: v.caption),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

// ============================================================
//  KEŞFET (video ızgarası)
// ============================================================
class ExploreScreen extends StatelessWidget {
  const ExploreScreen({super.key});

  @override
  Widget build(BuildContext context) {
    if (videos.isEmpty) return const _EmptyState();
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 12,
        title: Container(
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: Theme.of(context).brightness == Brightness.dark
                ? Colors.white12
                : Colors.black.withOpacity(.06),
            borderRadius: BorderRadius.circular(12),
          ),
          child: const Row(
            children: [
              Icon(Icons.search, size: 22, color: Colors.grey),
              SizedBox(width: 8),
              Text('Ara', style: TextStyle(color: Colors.grey, fontSize: 16)),
            ],
          ),
        ),
      ),
      body: GridView.builder(
        padding: const EdgeInsets.all(1.5),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            mainAxisSpacing: 1.5,
            crossAxisSpacing: 1.5,
            childAspectRatio: .75),
        itemCount: videos.length,
        itemBuilder: (context, i) => GestureDetector(
          onTap: () => openViewer(context, i),
          child: Stack(
            fit: StackFit.expand,
            children: [
              VideoThumb(videos[i]),
              const Positioned(
                top: 6,
                right: 6,
                child: Icon(Icons.play_arrow_rounded,
                    color: Colors.white, size: 22, shadows: [
                  Shadow(blurRadius: 6, color: Colors.black54)
                ]),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================
//  REELS (tam ekran, yukarı kaydır)
// ============================================================
class ReelsScreen extends StatefulWidget {
  final int? initialIndex; // belirtilirse akış bu videoyla başlar
  final bool showBack;
  const ReelsScreen({super.key, this.initialIndex, this.showBack = false});
  @override
  State<ReelsScreen> createState() => _ReelsScreenState();
}

class _ReelsScreenState extends State<ReelsScreen> {
  late final PageController _pc;
  late int _index;
  late final FeedSequence _seq;

  @override
  void initState() {
    super.initState();
    _seq = FeedSequence(startWith: widget.initialIndex);
    _index = 0;
    _pc = PageController();
  }

  @override
  void dispose() {
    _pc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (videos.isEmpty) return const _EmptyState();
    return Scaffold(
      backgroundColor: Colors.black,
      body: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light,
        child: Stack(
          children: [
            PageView.builder(
              controller: _pc,
              scrollDirection: Axis.vertical,
              onPageChanged: (i) => setState(() => _index = i),
              itemBuilder: (_, i) => ReelPage(
                  key: ValueKey('reel_$i'),
                  item: videos[_seq.at(i)],
                  active: i == _index),
            ),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                child: Row(
                  children: [
                    if (widget.showBack)
                      IconButton(
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.arrow_back_ios_new_rounded,
                            color: Colors.white),
                      )
                    else
                      const SizedBox(width: 12),
                    const Text('Reels',
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: 22,
                            fontWeight: FontWeight.w700)),
                    const Spacer(),
                    const Icon(Icons.camera_alt_outlined, color: Colors.white),
                    const SizedBox(width: 8),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class ReelPage extends StatefulWidget {
  final VideoItem item;
  final bool active;
  const ReelPage({super.key, required this.item, required this.active});
  @override
  State<ReelPage> createState() => _ReelPageState();
}

class _ReelPageState extends State<ReelPage> {
  late final VideoPlayerController _c;
  bool _ready = false;
  bool _heart = false;
  bool _userPaused = false;

  @override
  void initState() {
    super.initState();
    _c = VideoPlayerController.asset(widget.item.asset)..setLooping(true);
    _c.initialize().then((_) {
      if (!mounted) return;
      setState(() => _ready = true);
      if (widget.active) _c.play();
    }).catchError((_) {});
    _c.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void didUpdateWidget(covariant ReelPage old) {
    super.didUpdateWidget(old);
    if (!_ready) return;
    if (widget.active && !old.active) {
      _userPaused = false;
      _c.seekTo(Duration.zero);
      _c.play();
    } else if (!widget.active && old.active) {
      _c.pause();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _togglePlay() {
    if (!_ready) return;
    if (_c.value.isPlaying) {
      _userPaused = true;
      _c.pause();
    } else {
      _userPaused = false;
      _c.play();
    }
  }

  void _doubleTapLike() {
    appState.toggleLike(widget.item.id, force: true);
    setState(() => _heart = true);
    Future.delayed(const Duration(milliseconds: 700), () {
      if (mounted) setState(() => _heart = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final v = widget.item;
    return ListenableBuilder(
      listenable: appState,
      builder: (context, _) {
        final liked = appState.liked.contains(v.id);
        final saved = appState.saved.contains(v.id);
        final likes = v.baseLikes + (liked ? 1 : 0);
        return GestureDetector(
          onTap: _togglePlay,
          onDoubleTap: _doubleTapLike,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Container(color: v.color.withOpacity(.3)),
              if (_ready)
                FittedBox(
                  fit: BoxFit.cover,
                  child: SizedBox(
                      width: _c.value.size.width,
                      height: _c.value.size.height,
                      child: VideoPlayer(_c)),
                ),
              // alt gradyan
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: 300,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.bottomCenter,
                      end: Alignment.topCenter,
                      colors: [Colors.black.withOpacity(.75), Colors.transparent],
                    ),
                  ),
                ),
              ),
              if (_ready && _userPaused && !_c.value.isPlaying)
                const Center(
                    child: Icon(Icons.play_arrow_rounded,
                        color: Colors.white70, size: 90)),
              Center(
                child: AnimatedScale(
                  scale: _heart ? 1 : .4,
                  duration: const Duration(milliseconds: 250),
                  curve: Curves.elasticOut,
                  child: AnimatedOpacity(
                    opacity: _heart ? 1 : 0,
                    duration: const Duration(milliseconds: 200),
                    child: const Icon(Icons.favorite,
                        color: Colors.white, size: 120),
                  ),
                ),
              ),
              // sağ butonlar
              Positioned(
                right: 10,
                bottom: 90,
                child: Column(
                  children: [
                    _ReelAction(
                      icon: liked ? Icons.favorite : Icons.favorite_border,
                      color: liked ? const Color(0xFFFF3040) : Colors.white,
                      label: formatCount(likes),
                      onTap: () => appState.toggleLike(v.id),
                    ),
                    const SizedBox(height: 18),
                    const _ReelAction(
                        icon: Icons.chat_bubble_outline, label: 'Yorum'),
                    const SizedBox(height: 18),
                    const _ReelAction(icon: Icons.send_outlined, label: 'Gönder'),
                    const SizedBox(height: 18),
                    _ReelAction(
                      icon: saved ? Icons.bookmark : Icons.bookmark_border,
                      label: saved ? 'Kaydedildi' : 'Kaydet',
                      onTap: () => appState.toggleSave(v.id),
                    ),
                  ],
                ),
              ),
              // sol alt bilgi
              Positioned(
                left: 14,
                right: 84,
                bottom: 80,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        GradientRing(size: 44, child: Avatar(v, radius: 16)),
                        const SizedBox(width: 8),
                        Text(v.user,
                            style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                                fontSize: 15)),
                        const SizedBox(width: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                              border: Border.all(color: Colors.white70),
                              borderRadius: BorderRadius.circular(8)),
                          child: const Text('Takip Et',
                              style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(v.caption,
                        style: const TextStyle(color: Colors.white, fontSize: 14)),
                    const SizedBox(height: 8),
                    const Row(
                      children: [
                        Icon(Icons.music_note, color: Colors.white, size: 14),
                        SizedBox(width: 4),
                        Text('Orijinal ses',
                            style: TextStyle(color: Colors.white, fontSize: 12)),
                      ],
                    ),
                  ],
                ),
              ),
              if (_ready)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: VideoProgressIndicator(_c,
                      allowScrubbing: true,
                      padding: EdgeInsets.zero,
                      colors: const VideoProgressColors(
                          playedColor: Colors.white,
                          bufferedColor: Colors.white24,
                          backgroundColor: Colors.white12)),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _ReelAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback? onTap;
  const _ReelAction(
      {required this.icon,
      required this.label,
      this.color = Colors.white,
      this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Column(
        children: [
          Icon(icon, color: color, size: 32, shadows: const [
            Shadow(blurRadius: 8, color: Colors.black45)
          ]),
          const SizedBox(height: 3),
          Text(label,
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  shadows: [Shadow(blurRadius: 6, color: Colors.black54)])),
        ],
      ),
    );
  }
}

// ============================================================
//  PROFİL (tema seçimi + beğenilenler / kaydedilenler)
// ============================================================
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});
  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  int _section = 0; // 0 beğenilenler, 1 kaydedilenler

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('benim.profilim',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 20)),
        actions: [
          IconButton(onPressed: () {}, icon: const Icon(Icons.add_box_outlined)),
          IconButton(onPressed: () {}, icon: const Icon(Icons.menu)),
        ],
      ),
      body: ListenableBuilder(
        listenable: appState,
        builder: (context, _) {
          final ids = (_section == 0 ? appState.liked : appState.saved)
              .where((e) => e < videos.length)
              .toList()
            ..sort();
          return CustomScrollView(
            slivers: [
              SliverToBoxAdapter(child: _header(context)),
              SliverToBoxAdapter(child: _themeCard(context)),
              SliverToBoxAdapter(child: _tabs(context)),
              if (ids.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Text(
                        _section == 0
                            ? 'Henüz beğendiğin video yok'
                            : 'Henüz kaydettiğin video yok',
                        style: const TextStyle(color: Colors.grey),
                      ),
                    ),
                  ),
                )
              else
                SliverGrid(
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 3,
                      mainAxisSpacing: 1.5,
                      crossAxisSpacing: 1.5,
                      childAspectRatio: .75),
                  delegate: SliverChildBuilderDelegate(
                    childCount: ids.length,
                    (context, i) => GestureDetector(
                      onTap: () => openViewer(context, ids[i]),
                      child: VideoThumb(videos[ids[i]]),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _header(BuildContext context) {
    Widget stat(String n, String l) => Column(
          children: [
            Text(n,
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            Text(l, style: const TextStyle(fontSize: 13)),
          ],
        );
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              GradientRing(
                size: 92,
                child: const CircleAvatar(
                  backgroundColor: Color(0xFFDD2A7B),
                  child: Icon(Icons.person, color: Colors.white, size: 44),
                ),
              ),
              const Spacer(),
              stat('${videos.length}', 'video'),
              const Spacer(),
              stat('12,4 B', 'takipçi'),
              const Spacer(),
              stat('318', 'takip'),
              const Spacer(),
            ],
          ),
          const SizedBox(height: 12),
          const Text('Otistik Videolar',
              style: TextStyle(fontWeight: FontWeight.w700)),
          const Text('İnternetsiz de eğlence var 🎬'),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: FilledButton.tonal(
                    onPressed: () {}, child: const Text('Profili düzenle')),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton.tonal(
                    onPressed: () {}, child: const Text('Profili paylaş')),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _themeCard(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: SizedBox(
        width: double.infinity,
        child: SegmentedButton<ThemeMode>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(
                value: ThemeMode.system,
                icon: Icon(Icons.brightness_auto, size: 18),
                label: Text('Sistem')),
            ButtonSegment(
                value: ThemeMode.light,
                icon: Icon(Icons.light_mode_outlined, size: 18),
                label: Text('Açık')),
            ButtonSegment(
                value: ThemeMode.dark,
                icon: Icon(Icons.dark_mode_outlined, size: 18),
                label: Text('Koyu')),
          ],
          selected: {appState.themeMode},
          onSelectionChanged: (s) => appState.setTheme(s.first),
        ),
      ),
    );
  }

  Widget _tabs(BuildContext context) {
    Widget tab(int i, IconData icon) => Expanded(
          child: InkWell(
            onTap: () => setState(() => _section = i),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 12),
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(
                    width: 2,
                    color: _section == i
                        ? Theme.of(context).colorScheme.onSurface
                        : Colors.transparent,
                  ),
                ),
              ),
              child: Icon(icon,
                  color: _section == i ? null : Colors.grey, size: 26),
            ),
          ),
        );
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(children: [
        tab(0, Icons.favorite_border_rounded),
        tab(1, Icons.bookmark_border_rounded),
      ]),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();
  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: Text(
            'Video bulunamadı.\n\nassets/videos/ klasörüne .mp4 veya .mov dosyaları ekle, sonra uygulamayı yeniden derle.',
            textAlign: TextAlign.center,
          ),
        ),
      ),
    );
  }
}

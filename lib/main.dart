import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:video_player/video_player.dart';

// ============================================================
//  AYARLAR
// ============================================================
const int kMaxVideos = 10; // yüklenebilecek en fazla video
const int kMaxPosts = 5; // eklenebilecek en fazla gönderi
const Color kOwnColor = Color(0xFFDD2A7B);

late Directory docsDir; // yüklenen dosyaların saklandığı klasör

// ============================================================
//  HESAPLAR (örnek hesaplar, videolar bunlara dağıtılır)
// ============================================================
class Account {
  final String username;
  final String name;
  final String bio;
  final Color color;
  final int followers;
  final int following;
  const Account(this.username, this.name, this.bio, this.color, this.followers,
      this.following);
}

const List<Account> accounts = [
  Account('enes batur', 'enes batur', 'epes patos citos',
      Color(0xFFFF7A59), 12400, 310),
  Account('oyle bi adam', 'otizimli', 'aaaaaaaaaaaaaaaaa', Color(0xFF4C8DFF),
      8900, 215),
  Account('taizozaki', 'Taizo Zaki', 'Bread',
      Color(0xFFB65CFF), 23100, 480),
  Account('junpei.zaki', 'Junpei Zaki', 'oyle biriyim',
      Color(0xFF2EC4A6), 7600, 190),
  Account('zero.point.galaxy........', 'zp galaxy', 'zp fortnite',
      Color(0xFFFF4D8D), 31500, 260),
  Account('fortnite', 'Fortnite', 'fortnite official',
      Color(0xFFFFB629), 18200, 340),
  Account('forrtnite', 'forrtnite', 'vfrjchnjhnbg', Color(0xFF6C63FF),
      5400, 150),
  Account('otistik.adam', 'Otistik', 'otistik insan',
      Color(0xFF00A8CC), 9700, 275),
];

Account? accountOf(String username) {
  for (final a in accounts) {
    if (a.username == username) return a;
  }
  return null;
}

// ============================================================
//  VİDEOLAR
//  assets/videos/ içindeki .mp4 ve .mov dosyaları otomatik bulunur,
//  kullanıcının yüklediği videolar da buraya eklenir.
// ============================================================
class VideoItem {
  final String key; // benzersiz kimlik (beğeni/yorum bununla saklanır)
  final String? asset;
  final String? filePath;
  final String? _user; // null ise video bana ait
  final String caption;
  final int baseLikes;
  final Color color;

  VideoItem({
    required this.key,
    this.asset,
    this.filePath,
    String? user,
    required this.caption,
    required this.baseLikes,
    required this.color,
  }) : _user = user;

  bool get isOwn => _user == null;
  String get user => _user ?? appState.username;
}

const _captions = [
  'ya rock',
  'aaaaaaaaaaaaaaaaa',
  'japan turning footsteps into electricity...',
  'yok ya',
  'mukemmel.video..........',
  'kiss me',
  'ouiaeuhjiuehhdienxo',
  'V stepped into crowd...',
];

List<VideoItem> bundledVideos = [];
List<VideoItem> videos = [];
Map<String, VideoItem> _videoMap = {};

VideoItem? videoByKey(String key) => _videoMap[key];

int _hash(String s) {
  var h = 2166136261;
  for (final c in s.codeUnits) {
    h ^= c;
    h = (h * 16777619) & 0xFFFFFFFF;
  }
  return h;
}

VideoItem _ownVideo(MyMedia m) => VideoItem(
      key: m.videoKey,
      filePath: m.path,
      user: null,
      caption: m.caption,
      baseLikes: 0,
      color: kOwnColor,
    );

void rebuildVideos() {
  videos = [
    ...bundledVideos,
    ...appState.myVideos.map(_ownVideo),
  ];
  _videoMap = {for (final v in videos) v.key: v};
}

Future<void> loadVideos() async {
  final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
  final paths = manifest.listAssets().where((p) {
    final l = p.toLowerCase();
    return l.startsWith('assets/videos/') &&
        (l.endsWith('.mp4') || l.endsWith('.mov'));
  }).toList()
    ..sort();
  final list = <VideoItem>[];
  for (final p in paths) {
    final h = _hash(p);
    final acc = accounts[h % accounts.length];
    list.add(VideoItem(
      key: p,
      asset: p,
      user: acc.username,
      caption: _captions[(h ~/ 7) % _captions.length],
      baseLikes: 300 + h % 3000,
      color: acc.color,
    ));
  }
  bundledVideos = list;
  rebuildVideos();
}

VideoPlayerController controllerFor(VideoItem v, {bool mix = false}) {
  final opts = VideoPlayerOptions(mixWithOthers: mix);
  if (v.asset != null) {
    return VideoPlayerController.asset(v.asset!, videoPlayerOptions: opts);
  }
  return VideoPlayerController.file(File(v.filePath!),
      videoPlayerOptions: opts);
}

// ============================================================
//  KULLANICININ YÜKLEDİKLERİ
// ============================================================
class MyMedia {
  final String file;
  final String caption;
  final int ts;
  MyMedia(this.file, this.caption, this.ts);

  String get path => '${docsDir.path}/$file';
  String get videoKey => 'up:$file';
  String get postKey => 'post:$file';

  Map<String, dynamic> toJson() => {'file': file, 'caption': caption, 'ts': ts};
  factory MyMedia.fromJson(Map<String, dynamic> j) => MyMedia(
      j['file'] as String, (j['caption'] ?? '') as String, (j['ts'] ?? 0) as int);
}

class Comment {
  final String text;
  final int ts;
  Comment(this.text, this.ts);
}

// ============================================================
//  UYGULAMA DURUMU (hepsi cihazda saklanır)
// ============================================================
class AppState extends ChangeNotifier {
  ThemeMode themeMode = ThemeMode.system;
  final Set<String> liked = {};
  final Set<String> saved = {};
  final Set<String> following = {};
  final Map<String, List<Comment>> comments = {};
  final List<MyMedia> myVideos = [];
  final List<MyMedia> myPosts = [];

  String displayName = 'Otistik Videolar';
  String username = 'benim.profilim';
  String bio = 'İnternetsiz de eğlence var 🎬';
  String? photoFile;

  SharedPreferences? _p;

  String? get photoPath =>
      photoFile == null ? null : '${docsDir.path}/$photoFile';

  Future<void> load() async {
    final p = _p = await SharedPreferences.getInstance();
    final t = p.getString('theme') ?? 'system';
    themeMode = ThemeMode.values
        .firstWhere((e) => e.name == t, orElse: () => ThemeMode.system);
    liked.addAll(p.getStringList('liked2') ?? []);
    saved.addAll(p.getStringList('saved2') ?? []);
    following.addAll(p.getStringList('following') ?? []);
    displayName = p.getString('displayName') ?? displayName;
    username = p.getString('username') ?? username;
    bio = p.getString('bio') ?? bio;
    photoFile = p.getString('photoFile');
    if (photoFile != null && !File(photoPath!).existsSync()) photoFile = null;

    try {
      final raw = p.getString('comments');
      if (raw != null) {
        final m = jsonDecode(raw) as Map<String, dynamic>;
        m.forEach((k, v) {
          comments[k] = (v as List)
              .map((e) => Comment(e['t'] as String, e['ts'] as int))
              .toList();
        });
      }
    } catch (_) {}
    myVideos.addAll(_loadMedia('myVideos'));
    myPosts.addAll(_loadMedia('myPosts'));
  }

  List<MyMedia> _loadMedia(String k) {
    final raw = _p?.getString(k);
    if (raw == null) return [];
    try {
      return (jsonDecode(raw) as List)
          .map((e) => MyMedia.fromJson(Map<String, dynamic>.from(e as Map)))
          .where((m) => File(m.path).existsSync())
          .toList();
    } catch (_) {
      return [];
    }
  }

  void _saveMedia(String k, List<MyMedia> list) {
    _p?.setString(k, jsonEncode(list.map((e) => e.toJson()).toList()));
  }

  void _saveComments() {
    final m = {
      for (final e in comments.entries)
        e.key: e.value.map((c) => {'t': c.text, 'ts': c.ts}).toList()
    };
    _p?.setString('comments', jsonEncode(m));
  }

  void setTheme(ThemeMode m) {
    themeMode = m;
    _p?.setString('theme', m.name);
    notifyListeners();
  }

  void toggleLike(String key, {bool? force}) {
    final want = force ?? !liked.contains(key);
    want ? liked.add(key) : liked.remove(key);
    _p?.setStringList('liked2', liked.toList());
    notifyListeners();
  }

  void toggleSave(String key) {
    saved.contains(key) ? saved.remove(key) : saved.add(key);
    _p?.setStringList('saved2', saved.toList());
    notifyListeners();
  }

  void toggleFollow(String user) {
    following.contains(user) ? following.remove(user) : following.add(user);
    _p?.setStringList('following', following.toList());
    notifyListeners();
  }

  List<Comment> commentsFor(String key) => comments[key] ?? const [];

  void addComment(String key, String text) {
    comments.putIfAbsent(key, () => []).add(
        Comment(text, DateTime.now().millisecondsSinceEpoch));
    _saveComments();
    notifyListeners();
  }

  void updateProfile({
    required String name,
    required String user,
    required String about,
  }) {
    displayName = name;
    username = user;
    bio = about;
    _p?.setString('displayName', name);
    _p?.setString('username', user);
    _p?.setString('bio', about);
    notifyListeners();
  }

  void setPhoto(String? file) {
    final old = photoPath;
    photoFile = file;
    if (file == null) {
      _p?.remove('photoFile');
    } else {
      _p?.setString('photoFile', file);
    }
    if (old != null) {
      try {
        File(old).deleteSync();
      } catch (_) {}
    }
    notifyListeners();
  }

  void addVideo(MyMedia m) {
    myVideos.add(m);
    _saveMedia('myVideos', myVideos);
    rebuildVideos();
    notifyListeners();
  }

  void addPost(MyMedia m) {
    myPosts.add(m);
    _saveMedia('myPosts', myPosts);
    notifyListeners();
  }

  void _forget(String key) {
    liked.remove(key);
    saved.remove(key);
    comments.remove(key);
    _p?.setStringList('liked2', liked.toList());
    _p?.setStringList('saved2', saved.toList());
    _saveComments();
  }

  void deleteVideo(MyMedia m) {
    myVideos.remove(m);
    try {
      File(m.path).deleteSync();
    } catch (_) {}
    _forget(m.videoKey);
    _saveMedia('myVideos', myVideos);
    rebuildVideos();
    notifyListeners();
  }

  void deletePost(MyMedia m) {
    myPosts.remove(m);
    try {
      File(m.path).deleteSync();
    } catch (_) {}
    _forget(m.postKey);
    _saveMedia('myPosts', myPosts);
    notifyListeners();
  }

  MyMedia? postByKey(String key) {
    for (final p in myPosts) {
      if (p.postKey == key) return p;
    }
    return null;
  }
}

final appState = AppState();

// ============================================================
//  GİRİŞ
// ============================================================
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  docsDir = await getApplicationDocumentsDirectory();
  await appState.load();
  await loadVideos();
  runApp(const OtistikVideolarApp());
}

const _brandGradient = LinearGradient(
  begin: Alignment.bottomLeft,
  end: Alignment.topRight,
  colors: [Color(0xFFFEDA77), Color(0xFFF58529), Color(0xFFDD2A7B), Color(0xFF8134AF)],
);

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
          onDestinationSelected: (i) {
            PostCard.pauseCurrent();
            setState(() => _tab = i);
          },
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
//  YARDIMCILAR
// ============================================================
String formatCount(int n) {
  String f(double v) =>
      v.toStringAsFixed(1).replaceAll('.', ',').replaceAll(',0', '');
  if (n >= 1000000) return '${f(n / 1000000)} Mn';
  if (n >= 1000) return '${f(n / 1000)} B';
  return '$n';
}

String timeAgo(int ts) {
  final d = DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(ts));
  if (d.inMinutes < 1) return 'şimdi';
  if (d.inMinutes < 60) return '${d.inMinutes} dk';
  if (d.inHours < 24) return '${d.inHours} sa';
  if (d.inDays < 7) return '${d.inDays} gn';
  return '${(d.inDays / 7).floor()} hf';
}

String _fileExt(String path, String fallback) {
  final i = path.lastIndexOf('.');
  if (i < 0) return fallback;
  final e = path.substring(i).toLowerCase();
  return e.length <= 5 ? e : fallback;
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

/// Hesap adına göre avatar: kendi hesabım ise profil fotoğrafı.
class UserAvatar extends StatelessWidget {
  final String username;
  final double radius;
  const UserAvatar(this.username, {super.key, this.radius = 20});

  @override
  Widget build(BuildContext context) {
    final acc = accountOf(username);
    if (acc == null) {
      return ListenableBuilder(
        listenable: appState,
        builder: (_, __) {
          final p = appState.photoPath;
          return CircleAvatar(
            radius: radius,
            backgroundColor: kOwnColor,
            backgroundImage: p != null ? FileImage(File(p)) : null,
            child: p == null
                ? Icon(Icons.person, color: Colors.white, size: radius * 1.1)
                : null,
          );
        },
      );
    }
    return CircleAvatar(
      radius: radius,
      backgroundColor: acc.color,
      child: Text(acc.username[0].toUpperCase(),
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
    _c = controllerFor(widget.item, mix: true);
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

class PhotoThumb extends StatelessWidget {
  final MyMedia post;
  const PhotoThumb(this.post, {super.key});
  @override
  Widget build(BuildContext context) {
    return Image.file(File(post.path),
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => Container(
            color: Colors.grey.withOpacity(.3),
            child: const Icon(Icons.broken_image_outlined)));
  }
}

class _EmptyState extends StatelessWidget {
  final String text;
  const _EmptyState(
      {this.text =
          'Video bulunamadı.\n\nassets/videos/ klasörüne .mp4 veya .mov dosyaları ekle ya da profilinden kendi videonu yükle.'});
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Text(text, textAlign: TextAlign.center),
      ),
    );
  }
}

// ---------- gezinme ----------
Future<void> openViewer(BuildContext context, String key,
    {List<VideoItem>? pool}) {
  PostCard.pauseCurrent();
  return Navigator.of(context).push(MaterialPageRoute(
    builder: (_) => ReelsScreen(startKey: key, pool: pool, showBack: true),
  ));
}

Future<void> openProfile(BuildContext context, String username) async {
  final acc = accountOf(username);
  if (acc == null) return; // kendi hesabım: Profil sekmesi zaten var
  PostCard.pauseCurrent();
  await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => AccountProfileScreen(account: acc)));
}

// ============================================================
//  OLUŞTUR: video çek / seç, gönderi ekle
// ============================================================
Future<void> showCreateSheet(BuildContext context) async {
  PostCard.pauseCurrent();
  await showModalBottomSheet(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: ListenableBuilder(
        listenable: appState,
        builder: (ctx, _) {
          final nv = appState.myVideos.length;
          final np = appState.myPosts.length;
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Padding(
                padding: EdgeInsets.only(bottom: 8),
                child: Text('Oluştur',
                    style:
                        TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
              ),
              ListTile(
                leading: const Icon(Icons.videocam_outlined),
                title: const Text('Kamerayla video çek'),
                subtitle: Text('Video: $nv/$kMaxVideos'),
                onTap: () {
                  Navigator.pop(ctx);
                  addVideoFlow(context, ImageSource.camera);
                },
              ),
              ListTile(
                leading: const Icon(Icons.video_library_outlined),
                title: const Text('Cihazdan video seç'),
                subtitle: Text('Video: $nv/$kMaxVideos'),
                onTap: () {
                  Navigator.pop(ctx);
                  addVideoFlow(context, ImageSource.gallery);
                },
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.photo_camera_outlined),
                title: const Text('Fotoğraf çekip gönderi ekle'),
                subtitle: Text('Gönderi: $np/$kMaxPosts'),
                onTap: () {
                  Navigator.pop(ctx);
                  addPostFlow(context, ImageSource.camera);
                },
              ),
              ListTile(
                leading: const Icon(Icons.photo_library_outlined),
                title: const Text('Cihazdan gönderi ekle'),
                subtitle: Text('Gönderi: $np/$kMaxPosts'),
                onTap: () {
                  Navigator.pop(ctx);
                  addPostFlow(context, ImageSource.gallery);
                },
              ),
              const SizedBox(height: 8),
            ],
          );
        },
      ),
    ),
  );
}

Future<String?> askCaption(BuildContext context, String title) {
  return showDialog<String>(
    context: context,
    builder: (_) => _CaptionDialog(title: title),
  );
}

class _CaptionDialog extends StatefulWidget {
  final String title;
  const _CaptionDialog({required this.title});
  @override
  State<_CaptionDialog> createState() => _CaptionDialogState();
}

class _CaptionDialogState extends State<_CaptionDialog> {
  final _ctl = TextEditingController();

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _ctl,
        maxLength: 200,
        maxLines: 3,
        minLines: 1,
        textCapitalization: TextCapitalization.sentences,
        decoration:
            const InputDecoration(hintText: 'Açıklama yaz (isteğe bağlı)'),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Vazgeç')),
        FilledButton(
            onPressed: () => Navigator.pop(context, _ctl.text.trim()),
            child: const Text('Paylaş')),
      ],
    );
  }
}

Future<void> addVideoFlow(BuildContext context, ImageSource src) async {
  final messenger = ScaffoldMessenger.of(context);
  if (appState.myVideos.length >= kMaxVideos) {
    messenger.showSnackBar(const SnackBar(
        content: Text(
            'En fazla $kMaxVideos video yükleyebilirsin. Önce birini sil.')));
    return;
  }
  try {
    final picked = await ImagePicker().pickVideo(source: src);
    if (picked == null) return;
    final ts = DateTime.now().millisecondsSinceEpoch;
    final name = 'vid_$ts${_fileExt(picked.path, '.mp4')}';
    final dest = File('${docsDir.path}/$name');
    await File(picked.path).copy(dest.path);
    if (!context.mounted) return;
    final caption = await askCaption(context, 'Video açıklaması');
    if (caption == null) {
      try {
        dest.deleteSync();
      } catch (_) {}
      return;
    }
    appState.addVideo(MyMedia(name, caption, ts));
    messenger.showSnackBar(const SnackBar(content: Text('Video yüklendi ✔')));
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text('Video eklenemedi: $e')));
  }
}

Future<void> addPostFlow(BuildContext context, ImageSource src) async {
  final messenger = ScaffoldMessenger.of(context);
  if (appState.myPosts.length >= kMaxPosts) {
    messenger.showSnackBar(const SnackBar(
        content: Text(
            'En fazla $kMaxPosts gönderi ekleyebilirsin. Önce birini sil.')));
    return;
  }
  try {
    final picked = await ImagePicker()
        .pickImage(source: src, maxWidth: 1600, imageQuality: 88);
    if (picked == null) return;
    final ts = DateTime.now().millisecondsSinceEpoch;
    final name = 'post_$ts${_fileExt(picked.path, '.jpg')}';
    final dest = File('${docsDir.path}/$name');
    await File(picked.path).copy(dest.path);
    if (!context.mounted) return;
    final caption = await askCaption(context, 'Gönderi açıklaması');
    if (caption == null) {
      try {
        dest.deleteSync();
      } catch (_) {}
      return;
    }
    appState.addPost(MyMedia(name, caption, ts));
    messenger
        .showSnackBar(const SnackBar(content: Text('Gönderi eklendi ✔')));
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text('Gönderi eklenemedi: $e')));
  }
}

// ---------- silme ----------
Future<bool> confirmDelete(BuildContext context, String what) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('$what silinsin mi?'),
      content: const Text('Bu işlem geri alınamaz.'),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Vazgeç')),
        TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Sil', style: TextStyle(color: Colors.red))),
      ],
    ),
  );
  return r == true;
}

Future<bool> deleteOwnVideo(BuildContext context, VideoItem v) async {
  if (!await confirmDelete(context, 'Video')) return false;
  final i = appState.myVideos.indexWhere((m) => m.videoKey == v.key);
  if (i < 0) return false;
  appState.deleteVideo(appState.myVideos[i]);
  return true;
}

Future<bool> deleteOwnPost(BuildContext context, MyMedia p) async {
  if (!await confirmDelete(context, 'Gönderi')) return false;
  appState.deletePost(p);
  return true;
}

Future<void> showMoreSheet(BuildContext context,
    {required String user, Future<void> Function()? onDelete}) {
  return showModalBottomSheet(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (onDelete != null)
            ListTile(
              leading: const Icon(Icons.delete_outline, color: Colors.red),
              title: const Text('Sil', style: TextStyle(color: Colors.red)),
              onTap: () {
                Navigator.pop(ctx);
                onDelete();
              },
            )
          else
            ListTile(
              leading: const Icon(Icons.person_outline),
              title: const Text('Profili görüntüle'),
              onTap: () {
                Navigator.pop(ctx);
                openProfile(context, user);
              },
            ),
          const SizedBox(height: 8),
        ],
      ),
    ),
  );
}

// ============================================================
//  YORUMLAR (sadece senin yorumların, kalıcı)
// ============================================================
void showComments(BuildContext context, String key) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _CommentsSheet(itemKey: key),
  );
}

class _CommentsSheet extends StatefulWidget {
  final String itemKey;
  const _CommentsSheet({required this.itemKey});
  @override
  State<_CommentsSheet> createState() => _CommentsSheetState();
}

class _CommentsSheetState extends State<_CommentsSheet> {
  final _ctl = TextEditingController();

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  void _send() {
    final t = _ctl.text.trim();
    if (t.isEmpty) return;
    appState.addComment(widget.itemKey, t);
    _ctl.clear();
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final h = mq.size.height;
    final inset = mq.viewInsets.bottom;
    final sheetH = min(h * .62, max(220.0, h - inset - 140));
    return Padding(
      padding: EdgeInsets.only(bottom: inset),
      child: SizedBox(
        height: sheetH,
        child: Column(
          children: [
            const Text('Yorumlar',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            const Divider(height: 1),
            Expanded(
              child: ListenableBuilder(
                listenable: appState,
                builder: (context, _) {
                  final list =
                      appState.commentsFor(widget.itemKey).reversed.toList();
                  if (list.isEmpty) {
                    return const Center(
                      child: Text('Henüz yorum yok.\nİlk yorumu sen yaz.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.grey)),
                    );
                  }
                  return ListView.builder(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    itemCount: list.length,
                    itemBuilder: (context, i) {
                      final c = list[i];
                      return Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 8),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            UserAvatar(appState.username, radius: 16),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Text(appState.username,
                                          style: const TextStyle(
                                              fontWeight: FontWeight.w700,
                                              fontSize: 13)),
                                      const SizedBox(width: 8),
                                      Text(timeAgo(c.ts),
                                          style: const TextStyle(
                                              color: Colors.grey,
                                              fontSize: 12)),
                                    ],
                                  ),
                                  const SizedBox(height: 2),
                                  Text(c.text),
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  );
                },
              ),
            ),
            const Divider(height: 1),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 6, 8, 6),
                child: Row(
                  children: [
                    UserAvatar(appState.username, radius: 16),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _ctl,
                        minLines: 1,
                        maxLines: 3,
                        textCapitalization: TextCapitalization.sentences,
                        onSubmitted: (_) => _send(),
                        decoration: const InputDecoration(
                            hintText: 'Yorum ekle...',
                            border: InputBorder.none),
                      ),
                    ),
                    ValueListenableBuilder<TextEditingValue>(
                      valueListenable: _ctl,
                      builder: (_, v, __) => TextButton(
                        onPressed: v.text.trim().isEmpty ? null : _send,
                        child: const Text('Paylaş'),
                      ),
                    ),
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

// ============================================================
//  SONSUZ RASTGELE AKIŞ
//  Her turda tüm videolar karışık gelir, tur bitince yeni tur başlar.
//  includePosts açıksa kendi gönderilerin her turda rastgele yerlere girer.
// ============================================================
class FeedSequence {
  final List<VideoItem> Function() pool;
  final bool includePosts;
  final List<String> _items = [];
  final Random _rng = Random();

  FeedSequence(
      {required this.pool, this.includePosts = false, String? startKey}) {
    if (startKey != null && pool().any((v) => v.key == startKey)) {
      _items.add(startKey);
    }
  }

  String? at(int i) {
    while (_items.length <= i) {
      final before = _items.length;
      _extend();
      if (_items.length == before) return null;
    }
    return _items[i];
  }

  void _extend() {
    final batch = pool().map((v) => v.key).toList()..shuffle(_rng);
    if (includePosts) {
      for (final p in appState.myPosts) {
        batch.insert(_rng.nextInt(batch.length + 1), p.postKey);
      }
    }
    if (batch.isEmpty) return;
    if (_items.length == 1 && batch.length > 1) batch.remove(_items[0]);
    if (batch.length > 1 && _items.isNotEmpty && batch.first == _items.last) {
      final t = batch.first;
      batch[0] = batch.last;
      batch[batch.length - 1] = t;
    }
    _items.addAll(batch);
  }
}

// ============================================================
//  ANA SAYFA
// ============================================================
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final FeedSequence _seq =
      FeedSequence(pool: () => videos, includePosts: true);

  @override
  Widget build(BuildContext context) {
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
              onPressed: () => showCreateSheet(context),
              icon: const Icon(Icons.add_box_outlined)),
          IconButton(
              onPressed: () {},
              icon: const Icon(Icons.favorite_border_rounded)),
        ],
      ),
      body: ListenableBuilder(
        listenable: appState,
        builder: (context, _) {
          if (videos.isEmpty && appState.myPosts.isEmpty) {
            return const Column(
              children: [
                _StoriesRow(),
                Expanded(child: _EmptyState()),
              ],
            );
          }
          return ListView.builder(
            itemBuilder: (context, i) {
              if (i == 0) return const _StoriesRow();
              final key = _seq.at(i - 1);
              if (key == null) return const SizedBox.shrink();
              if (key.startsWith('post:')) {
                final p = appState.postByKey(key);
                if (p == null) return const SizedBox.shrink();
                return PhotoPostCard(key: ValueKey('post_$i'), post: p);
              }
              final v = videoByKey(key);
              if (v == null) return const SizedBox.shrink();
              return PostCard(key: ValueKey('post_$i'), item: v);
            },
          );
        },
      ),
    );
  }
}

class _StoriesRow extends StatelessWidget {
  const _StoriesRow();

  @override
  Widget build(BuildContext context) {
    final accs = accounts
        .where((a) => videos.any((v) => v.user == a.username))
        .toList();
    return Column(
      children: [
        SizedBox(
          height: 122,
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            scrollDirection: Axis.horizontal,
            itemCount: accs.length + 1,
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (context, i) {
              if (i == 0) {
                return GestureDetector(
                  onTap: () => showCreateSheet(context),
                  child: Column(
                    children: [
                      SizedBox(
                        width: 74,
                        height: 74,
                        child: Stack(
                          children: [
                            Center(
                                child: UserAvatar(appState.username,
                                    radius: 33)),
                            Positioned(
                              right: 2,
                              bottom: 2,
                              child: Container(
                                decoration: BoxDecoration(
                                  color: const Color(0xFF0095F6),
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                      color: Theme.of(context)
                                          .scaffoldBackgroundColor,
                                      width: 2),
                                ),
                                child: const Icon(Icons.add,
                                    size: 18, color: Colors.white),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 4),
                      const Text('Ekle', style: TextStyle(fontSize: 12)),
                    ],
                  ),
                );
              }
              final a = accs[i - 1];
              final list = videos.where((v) => v.user == a.username).toList();
              return GestureDetector(
                onTap: () => openViewer(context, list.first.key, pool: list),
                child: Column(
                  children: [
                    GradientRing(
                        size: 74, child: UserAvatar(a.username, radius: 30)),
                    const SizedBox(height: 4),
                    SizedBox(
                      width: 74,
                      child: Text(a.username,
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

// Beğen / yorum / kaydet satırı + altındaki yazılar (video ve fotoğraf için ortak)
class _PostFooter extends StatelessWidget {
  final String itemKey;
  final int baseLikes;
  final String user;
  final String caption;
  const _PostFooter({
    required this.itemKey,
    required this.baseLikes,
    required this.user,
    required this.caption,
  });

  @override
  Widget build(BuildContext context) {
    final liked = appState.liked.contains(itemKey);
    final saved = appState.saved.contains(itemKey);
    final likes = baseLikes + (liked ? 1 : 0);
    final n = appState.commentsFor(itemKey).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Row(
            children: [
              IconButton(
                onPressed: () => appState.toggleLike(itemKey),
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
                  onPressed: () => showComments(context, itemKey),
                  icon: const Icon(Icons.chat_bubble_outline, size: 26)),
              IconButton(
                  onPressed: () {},
                  icon: const Icon(Icons.send_outlined, size: 26)),
              const Spacer(),
              IconButton(
                onPressed: () => appState.toggleSave(itemKey),
                icon: Icon(
                    saved ? Icons.bookmark : Icons.bookmark_border_rounded,
                    size: 28),
              ),
            ],
          ),
        ),
        if (likes > 0)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Text('${formatCount(likes)} beğenme',
                style: const TextStyle(fontWeight: FontWeight.w700)),
          ),
        if (caption.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 0),
            child: RichText(
              text: TextSpan(
                style: DefaultTextStyle.of(context).style,
                children: [
                  TextSpan(
                      text: '$user ',
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  TextSpan(text: caption),
                ],
              ),
            ),
          ),
        if (n > 0)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 6, 14, 0),
            child: GestureDetector(
              onTap: () => showComments(context, itemKey),
              child: Text('Tüm yorumları gör ($n)',
                  style: const TextStyle(color: Colors.grey)),
            ),
          ),
        const SizedBox(height: 18),
      ],
    );
  }
}

class _SpeedChip extends StatelessWidget {
  final double speed;
  final VoidCallback onTap;
  const _SpeedChip({required this.speed, required this.onTap});

  static String label(double s) =>
      '${s == s.roundToDouble() ? s.toInt().toString() : s.toString()}x';

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
            color: Colors.black54, borderRadius: BorderRadius.circular(12)),
        child: Text(label(speed),
            style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w700)),
      ),
    );
  }
}

class _HoldBadge extends StatelessWidget {
  const _HoldBadge();
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
          color: Colors.black54, borderRadius: BorderRadius.circular(16)),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('2x',
              style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                  fontSize: 14)),
          SizedBox(width: 4),
          Icon(Icons.fast_forward_rounded, color: Colors.white, size: 18),
        ],
      ),
    );
  }
}

const _speeds = [1.0, 1.5, 2.0, 0.5];

// ============================================================
//  VİDEO GÖNDERİ KARTI
//  dokun: oynat/durdur | çift dokun: beğen | basılı tut: 2x hız
// ============================================================
class PostCard extends StatefulWidget {
  final VideoItem item;
  const PostCard({super.key, required this.item});

  static VideoPlayerController? _current;
  static void pauseCurrent() {
    try {
      _current?.pause();
    } catch (_) {}
  }

  @override
  State<PostCard> createState() => _PostCardState();
}

class _PostCardState extends State<PostCard> {
  late final VideoPlayerController _c;
  bool _ready = false;
  bool _heart = false;
  bool _hold = false;
  double _speed = 1.0;

  @override
  void initState() {
    super.initState();
    _c = controllerFor(widget.item)..setLooping(true);
    _c.initialize().then((_) {
      if (mounted) setState(() => _ready = true);
    }).catchError((_) {});
    _c.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    if (PostCard._current == _c) PostCard._current = null;
    _c.dispose();
    super.dispose();
  }

  void _togglePlay() {
    if (!_ready) return;
    if (_c.value.isPlaying) {
      _c.pause();
    } else {
      if (PostCard._current != null && PostCard._current != _c) {
        PostCard.pauseCurrent();
      }
      PostCard._current = _c;
      _c.play();
    }
  }

  void _doubleTapLike() {
    appState.toggleLike(widget.item.key, force: true);
    setState(() => _heart = true);
    Future.delayed(const Duration(milliseconds: 700), () {
      if (mounted) setState(() => _heart = false);
    });
  }

  void _holdStart() {
    if (!_ready || !_c.value.isPlaying) return;
    setState(() => _hold = true);
    _c.setPlaybackSpeed(2.0);
  }

  void _holdEnd() {
    if (!_hold) return;
    setState(() => _hold = false);
    _c.setPlaybackSpeed(_speed);
  }

  void _cycleSpeed() {
    final next = _speeds[(_speeds.indexOf(_speed) + 1) % _speeds.length];
    setState(() => _speed = next);
    _c.setPlaybackSpeed(next);
  }

  @override
  Widget build(BuildContext context) {
    final v = widget.item;
    final ar = _ready ? _c.value.aspectRatio.clamp(0.8, 1.91).toDouble() : 0.8;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
          child: Row(
            children: [
              GestureDetector(
                onTap: () => openProfile(context, v.user),
                child: Row(
                  children: [
                    GradientRing(
                        size: 42, child: UserAvatar(v.user, radius: 16)),
                    const SizedBox(width: 10),
                    Text(v.user,
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                  ],
                ),
              ),
              const Spacer(),
              IconButton(
                onPressed: () => showMoreSheet(
                  context,
                  user: v.user,
                  onDelete: v.isOwn ? () => deleteOwnVideo(context, v) : null,
                ),
                icon: const Icon(Icons.more_horiz),
              ),
            ],
          ),
        ),
        GestureDetector(
          onTap: _togglePlay,
          onDoubleTap: _doubleTapLike,
          onLongPressStart: (_) => _holdStart(),
          onLongPressEnd: (_) => _holdEnd(),
          child: AspectRatio(
            aspectRatio: ar,
            child: Stack(
              alignment: Alignment.center,
              fit: StackFit.expand,
              children: [
                if (!_ready) Container(color: v.color.withOpacity(.25)),
                // Video tam sığar (taşmaz), boşluklar uygulama renginde kalır
                if (_ready)
                  Center(
                    child: AspectRatio(
                        aspectRatio: _c.value.aspectRatio,
                        child: VideoPlayer(_c)),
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
                if (_hold)
                  const Positioned(top: 10, child: _HoldBadge()),
                if (_ready)
                  Positioned(
                    right: 8,
                    bottom: 10,
                    child: _SpeedChip(speed: _speed, onTap: _cycleSpeed),
                  ),
                if (_ready)
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: VideoProgressIndicator(_c,
                        allowScrubbing: true,
                        padding: EdgeInsets.zero,
                        colors: VideoProgressColors(
                            playedColor: Theme.of(context).colorScheme.primary,
                            bufferedColor: Colors.grey.withOpacity(.4),
                            backgroundColor: Colors.grey.withOpacity(.2))),
                  ),
              ],
            ),
          ),
        ),
        _PostFooter(
            itemKey: v.key,
            baseLikes: v.baseLikes,
            user: v.user,
            caption: v.caption),
      ],
    );
  }
}

// ============================================================
//  FOTOĞRAFLI GÖNDERİ (kendi eklediklerin)
// ============================================================
class PhotoPostCard extends StatefulWidget {
  final MyMedia post;
  final VoidCallback? onDeleted;
  const PhotoPostCard({super.key, required this.post, this.onDeleted});
  @override
  State<PhotoPostCard> createState() => _PhotoPostCardState();
}

class _PhotoPostCardState extends State<PhotoPostCard> {
  bool _heart = false;

  void _doubleTapLike() {
    appState.toggleLike(widget.post.postKey, force: true);
    setState(() => _heart = true);
    Future.delayed(const Duration(milliseconds: 700), () {
      if (mounted) setState(() => _heart = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.post;
    final user = appState.username;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
          child: Row(
            children: [
              GradientRing(size: 42, child: UserAvatar(user, radius: 16)),
              const SizedBox(width: 10),
              Text(user, style: const TextStyle(fontWeight: FontWeight.w700)),
              const Spacer(),
              IconButton(
                onPressed: () => showMoreSheet(
                  context,
                  user: user,
                  onDelete: () async {
                    final ok = await deleteOwnPost(context, p);
                    if (ok) widget.onDeleted?.call();
                  },
                ),
                icon: const Icon(Icons.more_horiz),
              ),
            ],
          ),
        ),
        GestureDetector(
          onDoubleTap: _doubleTapLike,
          child: AspectRatio(
            aspectRatio: 0.8,
            child: Stack(
              alignment: Alignment.center,
              fit: StackFit.expand,
              children: [
                Image.file(File(p.path),
                    fit: BoxFit.contain,
                    errorBuilder: (_, __, ___) =>
                        const Center(child: Icon(Icons.broken_image_outlined))),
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
              ],
            ),
          ),
        ),
        ListenableBuilder(
          listenable: appState,
          builder: (_, __) => _PostFooter(
              itemKey: p.postKey,
              baseLikes: 0,
              user: user,
              caption: p.caption),
        ),
      ],
    );
  }
}

class PostViewerScreen extends StatelessWidget {
  final MyMedia post;
  const PostViewerScreen({super.key, required this.post});
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Gönderi')),
      body: ListView(
        children: [
          PhotoPostCard(post: post, onDeleted: () => Navigator.pop(context)),
        ],
      ),
    );
  }
}

// ============================================================
//  KEŞFET (hesap arama + video ızgarası)
// ============================================================
class ExploreScreen extends StatefulWidget {
  const ExploreScreen({super.key});
  @override
  State<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends State<ExploreScreen> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 12,
        title: Container(
          height: 40,
          decoration: BoxDecoration(
            color: dark ? Colors.white12 : Colors.black.withOpacity(.06),
            borderRadius: BorderRadius.circular(12),
          ),
          child: TextField(
            onChanged: (t) => setState(() => _q = t.trim().toLowerCase()),
            textAlignVertical: TextAlignVertical.center,
            decoration: const InputDecoration(
              border: InputBorder.none,
              isDense: true,
              prefixIcon: Icon(Icons.search, size: 22, color: Colors.grey),
              hintText: 'Hesap ara',
              hintStyle: TextStyle(color: Colors.grey),
            ),
          ),
        ),
      ),
      body: ListenableBuilder(
        listenable: appState,
        builder: (context, _) {
          if (_q.isNotEmpty) {
            final res = accounts
                .where((a) =>
                    a.username.toLowerCase().contains(_q) ||
                    a.name.toLowerCase().contains(_q))
                .toList();
            if (res.isEmpty) {
              return const _EmptyState(text: 'Sonuç bulunamadı');
            }
            return ListView(
              children: [
                for (final a in res)
                  ListTile(
                    leading: UserAvatar(a.username, radius: 24),
                    title: Text(a.username,
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(a.name),
                    trailing: appState.following.contains(a.username)
                        ? const Text('Takip ediliyor',
                            style: TextStyle(color: Colors.grey, fontSize: 12))
                        : null,
                    onTap: () => openProfile(context, a.username),
                  ),
              ],
            );
          }
          if (videos.isEmpty) return const _EmptyState();
          return GridView.builder(
            padding: const EdgeInsets.all(1.5),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                mainAxisSpacing: 1.5,
                crossAxisSpacing: 1.5,
                childAspectRatio: .75),
            itemCount: videos.length,
            itemBuilder: (context, i) => GestureDetector(
              onTap: () => openViewer(context, videos[i].key, pool: videos),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  VideoThumb(videos[i], key: ValueKey(videos[i].key)),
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
          );
        },
      ),
    );
  }
}

// ============================================================
//  REELS (tam ekran, yukarı kaydır, sonsuz)
// ============================================================
class ReelsScreen extends StatefulWidget {
  final String? startKey;
  final List<VideoItem>? pool;
  final bool showBack;
  const ReelsScreen({super.key, this.startKey, this.pool, this.showBack = false});
  @override
  State<ReelsScreen> createState() => _ReelsScreenState();
}

class _ReelsScreenState extends State<ReelsScreen> {
  late final PageController _pc = PageController();
  late final FeedSequence _seq = FeedSequence(
      pool: () => widget.pool ?? videos, startKey: widget.startKey);
  int _index = 0;

  @override
  void dispose() {
    _pc.dispose();
    super.dispose();
  }

  void _onDeleted() {
    if (widget.showBack) {
      Navigator.pop(context);
    } else {
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    if ((widget.pool ?? videos).isEmpty) {
      return Scaffold(
        appBar: widget.showBack ? AppBar() : null,
        body: const _EmptyState(),
      );
    }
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
              itemBuilder: (_, i) {
                final key = _seq.at(i);
                final v = key == null ? null : videoByKey(key);
                if (v == null) return const SizedBox.shrink();
                return ReelPage(
                  key: ValueKey('reel_${i}_$key'),
                  item: v,
                  active: i == _index,
                  onDeleted: _onDeleted,
                );
              },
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
                    IconButton(
                      onPressed: () => showCreateSheet(context),
                      icon: const Icon(Icons.camera_alt_outlined,
                          color: Colors.white),
                    ),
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
  final VoidCallback onDeleted;
  const ReelPage(
      {super.key,
      required this.item,
      required this.active,
      required this.onDeleted});
  @override
  State<ReelPage> createState() => _ReelPageState();
}

class _ReelPageState extends State<ReelPage> {
  late final VideoPlayerController _c;
  bool _ready = false;
  bool _heart = false;
  bool _userPaused = false;
  bool _hold = false;
  double _speed = 1.0;

  @override
  void initState() {
    super.initState();
    _c = controllerFor(widget.item)..setLooping(true);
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
    appState.toggleLike(widget.item.key, force: true);
    setState(() => _heart = true);
    Future.delayed(const Duration(milliseconds: 700), () {
      if (mounted) setState(() => _heart = false);
    });
  }

  void _holdStart() {
    if (!_ready || !_c.value.isPlaying) return;
    setState(() => _hold = true);
    _c.setPlaybackSpeed(2.0);
  }

  void _holdEnd() {
    if (!_hold) return;
    setState(() => _hold = false);
    _c.setPlaybackSpeed(_speed);
  }

  void _cycleSpeed() {
    final next = _speeds[(_speeds.indexOf(_speed) + 1) % _speeds.length];
    setState(() => _speed = next);
    _c.setPlaybackSpeed(next);
  }

  Future<void> _openProfile() async {
    if (accountOf(widget.item.user) == null) return;
    if (_ready) _c.pause();
    await openProfile(context, widget.item.user);
    if (mounted && _ready && widget.active && !_userPaused) _c.play();
  }

  @override
  Widget build(BuildContext context) {
    final v = widget.item;
    return ListenableBuilder(
      listenable: appState,
      builder: (context, _) {
        final liked = appState.liked.contains(v.key);
        final saved = appState.saved.contains(v.key);
        final likes = v.baseLikes + (liked ? 1 : 0);
        final nCom = appState.commentsFor(v.key).length;
        final isFollowing = appState.following.contains(v.user);
        return GestureDetector(
          onTap: _togglePlay,
          onDoubleTap: _doubleTapLike,
          onLongPressStart: (_) => _holdStart(),
          onLongPressEnd: (_) => _holdEnd(),
          child: Stack(
            fit: StackFit.expand,
            children: [
              Container(color: Colors.black),
              if (!_ready) Container(color: v.color.withOpacity(.3)),
              // Video ekrana tam sığar, taşmaz
              if (_ready)
                Center(
                  child: AspectRatio(
                      aspectRatio: _c.value.aspectRatio,
                      child: VideoPlayer(_c)),
                ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: 300,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.bottomCenter,
                        end: Alignment.topCenter,
                        colors: [
                          Colors.black.withOpacity(.75),
                          Colors.transparent
                        ],
                      ),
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
              if (_hold)
                const Align(
                  alignment: Alignment(0, -.75),
                  child: _HoldBadge(),
                ),
              // sağ butonlar
              Positioned(
                right: 10,
                bottom: 80,
                child: Column(
                  children: [
                    _ReelAction(
                      icon: liked ? Icons.favorite : Icons.favorite_border,
                      color: liked ? const Color(0xFFFF3040) : Colors.white,
                      label: formatCount(likes),
                      onTap: () => appState.toggleLike(v.key),
                    ),
                    const SizedBox(height: 14),
                    _ReelAction(
                      icon: Icons.chat_bubble_outline,
                      label: nCom > 0 ? '$nCom' : 'Yorum',
                      onTap: () => showComments(context, v.key),
                    ),
                    const SizedBox(height: 14),
                    const _ReelAction(icon: Icons.send_outlined, label: 'Gönder'),
                    const SizedBox(height: 14),
                    _ReelAction(
                      icon: saved ? Icons.bookmark : Icons.bookmark_border,
                      label: saved ? 'Kaydedildi' : 'Kaydet',
                      onTap: () => appState.toggleSave(v.key),
                    ),
                    const SizedBox(height: 14),
                    _SpeedChip(speed: _speed, onTap: _cycleSpeed),
                    const SizedBox(height: 10),
                    GestureDetector(
                      onTap: () async {
                        final wasPlaying = _ready && _c.value.isPlaying;
                        if (wasPlaying) _c.pause();
                        await showMoreSheet(
                          context,
                          user: v.user,
                          onDelete: v.isOwn
                              ? () async {
                                  if (await deleteOwnVideo(context, v)) {
                                    widget.onDeleted();
                                  }
                                }
                              : null,
                        );
                        if (mounted && wasPlaying && !_userPaused) _c.play();
                      },
                      child: const Icon(Icons.more_horiz,
                          color: Colors.white, size: 30),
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
                        GestureDetector(
                          onTap: _openProfile,
                          child: Row(
                            children: [
                              GradientRing(
                                  size: 44,
                                  child: UserAvatar(v.user, radius: 16)),
                              const SizedBox(width: 8),
                              Text(v.user,
                                  style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 15)),
                            ],
                          ),
                        ),
                        if (!v.isOwn) ...[
                          const SizedBox(width: 10),
                          GestureDetector(
                            onTap: () => appState.toggleFollow(v.user),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                  color: isFollowing
                                      ? Colors.white24
                                      : Colors.transparent,
                                  border: Border.all(color: Colors.white70),
                                  borderRadius: BorderRadius.circular(8)),
                              child: Text(
                                  isFollowing ? 'Takip ediliyor' : 'Takip Et',
                                  style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600)),
                            ),
                          ),
                        ],
                      ],
                    ),
                    if (v.caption.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Text(v.caption,
                          style: const TextStyle(
                              color: Colors.white, fontSize: 14)),
                    ],
                    const SizedBox(height: 8),
                    const Row(
                      children: [
                        Icon(Icons.music_note, color: Colors.white, size: 14),
                        SizedBox(width: 4),
                        Text('Orijinal ses',
                            style:
                                TextStyle(color: Colors.white, fontSize: 12)),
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
//  ORTAK PROFİL PARÇALARI
// ============================================================
Widget _stat(String n, String l) => Column(
      children: [
        Text(n,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
        Text(l, style: const TextStyle(fontSize: 13)),
      ],
    );

Widget videoGridSliver(BuildContext context, List<VideoItem> items,
    {bool deletable = false}) {
  return SliverGrid(
    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        mainAxisSpacing: 1.5,
        crossAxisSpacing: 1.5,
        childAspectRatio: .75),
    delegate: SliverChildBuilderDelegate(
      childCount: items.length,
      (context, i) {
        final v = items[i];
        return GestureDetector(
          onTap: () => openViewer(context, v.key, pool: items),
          onLongPress: deletable ? () => deleteOwnVideo(context, v) : null,
          child: Stack(
            fit: StackFit.expand,
            children: [
              VideoThumb(v, key: ValueKey(v.key)),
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
        );
      },
    ),
  );
}

// ============================================================
//  BAŞKA HESABIN PROFİLİ (sadece o hesabın videoları)
// ============================================================
class AccountProfileScreen extends StatelessWidget {
  final Account account;
  const AccountProfileScreen({super.key, required this.account});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appState,
      builder: (context, _) {
        final list =
            videos.where((v) => v.user == account.username).toList();
        final following = appState.following.contains(account.username);
        return Scaffold(
          appBar: AppBar(
            title: Text(account.username,
                style: const TextStyle(fontWeight: FontWeight.w700)),
          ),
          body: CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          GradientRing(
                              size: 92,
                              child:
                                  UserAvatar(account.username, radius: 40)),
                          const Spacer(),
                          _stat('${list.length}', 'video'),
                          const Spacer(),
                          _stat(
                              formatCount(
                                  account.followers + (following ? 1 : 0)),
                              'takipçi'),
                          const Spacer(),
                          _stat(formatCount(account.following), 'takip'),
                          const Spacer(),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(account.name,
                          style: const TextStyle(fontWeight: FontWeight.w700)),
                      Text(account.bio),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: following
                            ? FilledButton.tonal(
                                onPressed: () =>
                                    appState.toggleFollow(account.username),
                                child: const Text('Takip ediliyor'))
                            : FilledButton(
                                onPressed: () =>
                                    appState.toggleFollow(account.username),
                                child: const Text('Takip Et')),
                      ),
                    ],
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: Divider(height: 1, color: Theme.of(context).dividerColor),
              ),
              if (list.isEmpty)
                const SliverFillRemaining(
                  hasScrollBody: false,
                  child: _EmptyState(text: 'Bu hesabın henüz videosu yok'),
                )
              else
                videoGridSliver(context, list),
            ],
          ),
        );
      },
    );
  }
}

// ============================================================
//  KENDİ PROFİLİM
// ============================================================
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});
  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  // 0 videolarım, 1 gönderilerim, 2 beğenilenler, 3 kaydedilenler
  int _section = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: ListenableBuilder(
          listenable: appState,
          builder: (_, __) => Text(appState.username,
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 20)),
        ),
        actions: [
          IconButton(
              onPressed: () => showCreateSheet(context),
              icon: const Icon(Icons.add_box_outlined)),
        ],
      ),
      body: ListenableBuilder(
        listenable: appState,
        builder: (context, _) {
          final myVids = videos.where((v) => v.isOwn).toList();
          final liked = videos.where((v) => appState.liked.contains(v.key)).toList();
          final saved = videos.where((v) => appState.saved.contains(v.key)).toList();

          Widget content;
          switch (_section) {
            case 0:
              content = myVids.isEmpty
                  ? _empty('Henüz video yüklemedin\n(${myVids.length}/$kMaxVideos)\n\nSağ üstteki + ile ekleyebilirsin.')
                  : videoGridSliver(context, myVids, deletable: true);
              break;
            case 1:
              content = appState.myPosts.isEmpty
                  ? _empty('Henüz gönderi eklemedin\n(0/$kMaxPosts)\n\nSağ üstteki + ile ekleyebilirsin.')
                  : SliverGrid(
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 3,
                              mainAxisSpacing: 1.5,
                              crossAxisSpacing: 1.5,
                              childAspectRatio: .75),
                      delegate: SliverChildBuilderDelegate(
                        childCount: appState.myPosts.length,
                        (context, i) {
                          final p = appState.myPosts[i];
                          return GestureDetector(
                            onTap: () => Navigator.of(context).push(
                                MaterialPageRoute(
                                    builder: (_) =>
                                        PostViewerScreen(post: p))),
                            onLongPress: () => deleteOwnPost(context, p),
                            child: PhotoThumb(p),
                          );
                        },
                      ),
                    );
              break;
            case 2:
              content = liked.isEmpty
                  ? _empty('Henüz beğendiğin video yok')
                  : videoGridSliver(context, liked);
              break;
            default:
              content = saved.isEmpty
                  ? _empty('Henüz kaydettiğin video yok')
                  : videoGridSliver(context, saved);
          }

          return CustomScrollView(
            slivers: [
              SliverToBoxAdapter(child: _header(context)),
              SliverToBoxAdapter(child: _themeCard(context)),
              SliverToBoxAdapter(child: _tabs(context)),
              content,
            ],
          );
        },
      ),
    );
  }

  Widget _empty(String text) => SliverFillRemaining(
        hasScrollBody: false,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Text(text,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.grey)),
          ),
        ),
      );

  Widget _header(BuildContext context) {
    final count = appState.myVideos.length + appState.myPosts.length;
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              GradientRing(
                  size: 92, child: UserAvatar(appState.username, radius: 40)),
              const Spacer(),
              _stat('$count', 'paylaşım'),
              const Spacer(),
              _stat('0', 'takipçi'),
              const Spacer(),
              _stat('${appState.following.length}', 'takip'),
              const Spacer(),
            ],
          ),
          const SizedBox(height: 12),
          Text(appState.displayName,
              style: const TextStyle(fontWeight: FontWeight.w700)),
          if (appState.bio.isNotEmpty) Text(appState.bio),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: FilledButton.tonal(
                  onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute(
                          builder: (_) => const EditProfileScreen())),
                  child: const Text('Profili düzenle'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton.tonal(
                  onPressed: () => showCreateSheet(context),
                  child: const Text('Paylaş'),
                ),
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
        tab(0, Icons.grid_on),
        tab(1, Icons.image_outlined),
        tab(2, Icons.favorite_border_rounded),
        tab(3, Icons.bookmark_border_rounded),
      ]),
    );
  }
}

// ============================================================
//  PROFİL DÜZENLE (fotoğraf, ad, kullanıcı adı, biyografi)
// ============================================================
Future<void> changePhoto(BuildContext context, ImageSource src) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    final x = await ImagePicker()
        .pickImage(source: src, maxWidth: 900, imageQuality: 85);
    if (x == null) return;
    final name = 'profile_${DateTime.now().millisecondsSinceEpoch}.jpg';
    await File(x.path).copy('${docsDir.path}/$name');
    appState.setPhoto(name);
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text('Fotoğraf değiştirilemedi: $e')));
  }
}

Future<void> showPhotoSheet(BuildContext context) {
  return showModalBottomSheet(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.photo_library_outlined),
            title: const Text('Galeriden seç'),
            onTap: () {
              Navigator.pop(ctx);
              changePhoto(context, ImageSource.gallery);
            },
          ),
          ListTile(
            leading: const Icon(Icons.photo_camera_outlined),
            title: const Text('Fotoğraf çek'),
            onTap: () {
              Navigator.pop(ctx);
              changePhoto(context, ImageSource.camera);
            },
          ),
          if (appState.photoFile != null)
            ListTile(
              leading: const Icon(Icons.delete_outline, color: Colors.red),
              title: const Text('Fotoğrafı kaldır',
                  style: TextStyle(color: Colors.red)),
              onTap: () {
                Navigator.pop(ctx);
                appState.setPhoto(null);
              },
            ),
          const SizedBox(height: 8),
        ],
      ),
    ),
  );
}

class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});
  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  late final _name = TextEditingController(text: appState.displayName);
  late final _user = TextEditingController(text: appState.username);
  late final _bio = TextEditingController(text: appState.bio);

  @override
  void dispose() {
    _name.dispose();
    _user.dispose();
    _bio.dispose();
    super.dispose();
  }

  void _save() {
    final name = _name.text.trim();
    final user = _user.text.trim().toLowerCase();
    final messenger = ScaffoldMessenger.of(context);
    if (name.isEmpty) {
      messenger.showSnackBar(const SnackBar(content: Text('Ad boş olamaz')));
      return;
    }
    if (!RegExp(r'^[a-z0-9._]{3,30}$').hasMatch(user)) {
      messenger.showSnackBar(const SnackBar(
          content: Text(
              'Kullanıcı adı 3-30 karakter olmalı; sadece harf (a-z), rakam, nokta ve alt çizgi kullan')));
      return;
    }
    if (accountOf(user) != null) {
      messenger.showSnackBar(
          const SnackBar(content: Text('Bu kullanıcı adı başkasına ait')));
      return;
    }
    appState.updateProfile(name: name, user: user, about: _bio.text.trim());
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Profili düzenle',
            style: TextStyle(fontWeight: FontWeight.w700)),
        actions: [
          TextButton(
              onPressed: _save,
              child: const Text('Bitti',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16))),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Center(
            child: Column(
              children: [
                GestureDetector(
                  onTap: () => showPhotoSheet(context),
                  child: GradientRing(
                      size: 110,
                      child: UserAvatar(appState.username, radius: 48)),
                ),
                TextButton(
                  onPressed: () => showPhotoSheet(context),
                  child: const Text('Fotoğrafı değiştir'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _name,
            maxLength: 40,
            decoration: const InputDecoration(labelText: 'Ad'),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _user,
            maxLength: 30,
            autocorrect: false,
            decoration: const InputDecoration(labelText: 'Kullanıcı adı'),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _bio,
            maxLength: 150,
            maxLines: 3,
            minLines: 1,
            decoration: const InputDecoration(labelText: 'Biyografi'),
          ),
        ],
      ),
    );
  }
}

import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'data/store.dart';
import 'models.dart';
import 'theme.dart';
import 'ui/feed/calm_card.dart';
import 'ui/feed/clip_feed.dart';
import 'ui/timeline/timeline.dart';
import 'ui/create.dart';
import 'ui/inbox.dart';
import 'ui/profile/profile.dart';

void main() {
  runZonedGuarded(() {
    WidgetsFlutterBinding.ensureInitialized();
    // Never let a framework error kill the process: log and keep the UI up.
    FlutterError.onError = (d) =>
        FlutterError.presentError(d);
    PlatformDispatcher.instance.onError = (e, st) => true;
    final store = Store();
    runApp(MajraApp(store: store));
    // Init after first frame; init() itself is section-guarded and always
    // flips store.ready so the shell replaces the splash no matter what.
    store.init();
  }, (e, st) {
    // Last-resort swallow: a dead process helps no one.
  });
}

class MajraApp extends StatelessWidget {
  final Store store;
  const MajraApp({super.key, required this.store});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'مجرى',
      debugShowCheckedModeBanner: false,
      theme: Mj.theme(),
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: Uri.base.queryParameters['calm'] == '1'
          ? const Scaffold(body: SafeArea(child: CalmCard()))
          : Uri.base.queryParameters['probe'] == '1'
              ? Scaffold(backgroundColor: Colors.black,
                  body: Center(child: ProbeCard(
                    item: ContentItem(id: 'p', authorId: 'a', type: ContentType.clip,
                      text: '', topic: 0, createdAt: DateTime.now()),
                    onAnswer: (_) {})))
              : Shell(store: store),
    );
  }
}

class Shell extends StatefulWidget {
  final Store store;
  const Shell({super.key, required this.store});

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int _tab = _initialTab();

  static int _initialTab() {
    final t = Uri.base.queryParameters['tab'];
    return int.tryParse(t ?? '') ?? 0;
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.store;
    return AnimatedBuilder(
      animation: s,
      builder: (context, _) =>
          s.ready ? _shell(s) : const _Splash(),
    );
  }

  Widget _shell(Store s) {
    final pages = [
      ClipFeed(store: s),
      TimelineScreen(store: s),
      CreateScreen(store: s),
      InboxScreen(store: s),
      ProfileScreen(store: s, author: s.me),
    ];
    return Scaffold(
      body: IndexedStack(index: _tab, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.play_circle_outline),
            selectedIcon: Icon(Icons.play_circle_filled), label: 'المجرى'),
          NavigationDestination(icon: Icon(Icons.view_agenda_outlined),
            selectedIcon: Icon(Icons.view_agenda), label: 'المنشورات'),
          NavigationDestination(icon: Icon(Icons.add_circle_outline),
            selectedIcon: Icon(Icons.add_circle), label: 'انشر'),
          NavigationDestination(icon: Icon(Icons.forum_outlined),
            selectedIcon: Icon(Icons.forum), label: 'الرسائل'),
          NavigationDestination(icon: Icon(Icons.person_outline),
            selectedIcon: Icon(Icons.person), label: 'حسابي'),
        ],
      ),
    );
  }
}


class _Splash extends StatelessWidget {
  const _Splash();

  @override
  Widget build(BuildContext context) {
    return const Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: Mj.bg,
        body: Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('مجرى', style: TextStyle(
            fontFamily: Mj.display, fontSize: 44, color: Mj.ink)),
          SizedBox(height: 18),
          SizedBox(width: 26, height: 26,
            child: CircularProgressIndicator(strokeWidth: 2.4, color: Mj.amber)),
        ])),
      ),
    );
  }
}

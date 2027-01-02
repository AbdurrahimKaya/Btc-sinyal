import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:web_socket_channel/web_socket_channel.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_background/flutter_background.dart';
import 'demo.dart';

final notif = FlutterLocalNotificationsPlugin();
const bg = Color(0xFF0B0E11), card = Color(0xFF161B22), gold = Color(0xFFF0B90B);
const up = Color(0xFF0ECB81), down = Color(0xFFF6465D), soft = Color(0xFF848E9C);
double olcek = 1.0;
int kaydir = 0;
double birikim = 0;
Offset? imlec;
bool dalga = true;
bool onay = true;
List<List<int>> trend = [];

class Candle {
  double v = 0;
  final int t;
  final double o, h, l, c;
  Candle(this.t, this.o, this.h, this.l, this.c);
}

class Sig {
  final bool long;
  final double entry, sl, tp1, tp2;
  final int t;
  Sig(this.long, this.entry, this.sl, this.tp1, this.tp2, this.t);
}

class Liq {
  final double price, usd;
  final bool longLiq;
  final DateTime zaman = DateTime.now();
  Liq(this.price, this.usd, this.longLiq);
}

String f(double v) => v.toStringAsFixed(0);
String iki(int n) => n.toString().padLeft(2, '0');
String saat(DateTime t) => '${iki(t.hour)}:${iki(t.minute)}';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark(),
      home: const Home()));
}

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  List<Candle> cs = [];
  List<Sig> sigs = [];
  List<Liq> liqs = [];
  StreamSubscription? ks, ls;
  String durum = 'Veri cekiliyor...', servis = '?', tf = '1h';
  int sonBildirim = 0, adet = 60, baz = 60, surum = 0;
  bool cizgi = true, likit = true, bekliyor = false;

  @override
  void initState() {
    super.initState();
    init();
    demo.yukle();
    start();
  }

  Future<void> init() async {
    try {
      await notif.initialize(const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher')));
      await notif
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>()
          ?.requestNotificationsPermission();
      final ok = await FlutterBackground.initialize(
          androidConfig: FlutterBackgroundAndroidConfig(
              notificationTitle: 'BTC Sinyal',
              notificationText: 'Canli takip acik'));
      final acik = ok && await FlutterBackground.enableBackgroundExecution();
      servis = acik ? 'acik' : 'izin yok';
    } catch (e) {
      servis = '$e';
    }
  }

  Future<void> start() async {
    bekliyor = false;
    final no = ++surum;
    try {
      ks?.cancel();
      ls?.cancel();
      final r = await http
          .get(Uri.parse(
              'https://fapi.binance.com/fapi/v1/klines?symbol=BTCUSDT&interval=$tf&limit=1500'))
          .timeout(const Duration(seconds: 15));
      if (no != surum) return;
      if (r.statusCode != 200) throw 'HTTP ${r.statusCode}';
      cs = (jsonDecode(r.body) as List)
          .map((e) => Candle(e[0], double.parse(e[1]), double.parse(e[2]),
              double.parse(e[3]), double.parse(e[4]))..v = double.parse(e[5]))
          .toList();
      await trendAl();
if (no != surum) return;
      sigs = [];
      for (var i = 30; i < cs.length - 1; i++) {
        analyze(i, false);
      }
      ks = WebSocketChannel.connect(Uri.parse(
              'wss://fstream.binance.com/market/ws/btcusdt@kline_$tf'))
          .stream
          .listen(kline, onDone: retry, onError: (_) => retry());
      ls = WebSocketChannel.connect(Uri.parse(
              'wss://fstream.binance.com/market/ws/btcusdt@forceOrder'))
          .stream
          .listen((m) {
        final o = jsonDecode(m)['o'];
        final p = double.parse(o['ap'] == '0' ? o['p'] : o['ap']);
        liqs.insert(0, Liq(p, p * double.parse(o['q']), o['S'] == 'SELL'));
        if (liqs.length > 40) liqs.removeLast();
        if (mounted) setState(() {});
      }, onError: (_) {});
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted) setState(() => durum = 'Hata: $e');
      retry();
    }
  }

  void retry() {
    if (bekliyor || !mounted) return;
    bekliyor = true;
    Future.delayed(const Duration(seconds: 5), start);
  }

  void sec(String yeni) {
    setState(() {
      tf = yeni;
      cs = [];
      durum = 'Veri cekiliyor...';
    });
    start();
  }

  void kline(dynamic m) {
    if (cs.isEmpty) return;
    final k = jsonDecode(m)['k'];
    final c = Candle(k['t'], double.parse(k['o']), double.parse(k['h']),
        double.parse(k['l']), double.parse(k['c']));
    c.v = double.parse(k['v']);
    if (cs.last.t == c.t) {
      cs[cs.length - 1] = c;
    } else {
      cs.add(c);
      if (cs.length > 300) cs.removeAt(0);
    }
    demo.tik(c.c);
    if (k['x'] == true) {
  trendAl().catchError((_) {}).then((_) {
    final i = cs.indexWhere((e) => e.t == c.t);
    if (i >= 30) analyze(i, true);
    if (mounted) setState(() {});
  });
}
    final now = DateTime.now().millisecondsSinceEpoch;
    if (now - sonBildirim > 5000) {
      sonBildirim = now;
      notif.show(
          1,
          'BTC: ${c.c.toStringAsFixed(1)} \$',
          'Canli fiyat',
          NotificationDetails(
              android: AndroidNotificationDetails('fiyat', 'Canli fiyat',
                  importance: Importance.low,
                  priority: Priority.low,
                  ongoing: true,
                  onlyAlertOnce: true)));
    }
    if (mounted) setState(() {});
  }

  List<double> ema(int n) {
    final k = 2 / (n + 1);
    final o = [cs.first.c];
    for (var i = 1; i < cs.length; i++) {
      o.add(cs[i].c * k + o.last * (1 - k));
    }
    return o;
  }
  
Future<void> trendAl() async {
  final ust = {'1m': '15m', '5m': '1h', '15m': '1h', '1h': '4h', '4h': '1d'}[tf]!;
  final r = await http
      .get(Uri.parse(
          'https://fapi.binance.com/fapi/v1/klines?symbol=BTCUSDT&interval=$ust&limit=1500'))
      .timeout(const Duration(seconds: 15));
  if (r.statusCode != 200) throw 'HTTP ${r.statusCode}';
  double? a, b;
  final yeni = <List<int>>[];
  for (final e in jsonDecode(r.body) as List) {
    final c = double.parse(e[4]);
    a = a == null ? c : c * 0.2 + a * 0.8;
    b = b == null ? c : c * (2 / 22) + b * (20 / 22);
    yeni.add([e[6] as int, a > b ? 1 : -1]);
  }
  trend = yeni;
}
  void analyze(int n, bool bildir) {
    final a = ema(9), b = ema(21);
    double g = 0, d = 0, tr = 0;
    for (var i = n - 13; i <= n; i++) {
      final fark = cs[i].c - cs[i - 1].c;
      fark > 0 ? g += fark : d -= fark;
      final pc = cs[i - 1].c;
      tr += math.max(cs[i].h - cs[i].l,
          math.max((cs[i].h - pc).abs(), (cs[i].l - pc).abs()));
    }
    final r = d == 0 ? 100.0 : 100 - 100 / (1 + g / d);
    final x = tr / 14;
    final l = a[n - 1] <= b[n - 1] && a[n] > b[n] && r > 50 && r < 70;
    final s = a[n - 1] >= b[n - 1] && a[n] < b[n] && r < 50 && r > 30;
    if (!l && !s) return;
    if (onay) {
  final sure = {'1m': 60000, '5m': 300000, '15m': 900000, '1h': 3600000, '4h': 14400000}[tf]!;
  final gecerli = trend.where((x) => x[0] < cs[n].t + sure);
  if (gecerli.isEmpty || gecerli.last[1] != (l ? 1 : -1)) return;
    }
    final e = cs[n].c, y = l ? 1 : -1;
    final sig = Sig(l, e, e - y * 1.5 * x, e + y * 2.25 * x, e + y * 4.5 * x,
        cs[n].t);
    sigs.add(sig);
    if (bildir) {
      notif.show(
          DateTime.now().millisecondsSinceEpoch ~/ 1000,
          '${l ? 'LONG' : 'SHORT'} sinyali ($tf)',
          'Giris ${f(e)}  SL ${f(sig.sl)}\nTP1 ${f(sig.tp1)}  Hedef ${f(sig.tp2)}',
          NotificationDetails(
              android: AndroidNotificationDetails('sinyal', 'Sinyaller',
                  importance: Importance.max,
                  priority: Priority.high,
                  styleInformation: BigTextStyleInformation(''))));
    }
  }

  Widget kutu(String ad, double v, Color renk) => Expanded(
          child: Column(children: [
        Text(ad, style: const TextStyle(color: soft, fontSize: 11)),
        const SizedBox(height: 4),
        Text(f(v), style: TextStyle(color: renk, fontWeight: FontWeight.bold)),
      ]));
 Widget dugme(String ad, bool secili, VoidCallback bas) => Expanded(
    child: GestureDetector(
        onTap: bas,
        child: Container(
            height: 36,
            margin: const EdgeInsets.symmetric(horizontal: 3, vertical: 3),
            padding: const EdgeInsets.symmetric(horizontal: 4),
            alignment: Alignment.center,
            decoration: BoxDecoration(
                color: secili ? gold.withOpacity(0.15) : card,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: secili ? gold : Colors.white12)),
            child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(ad,
                    maxLines: 1,
                    style: TextStyle(
                        color: secili ? gold : soft,
                        fontSize: 13,
                        fontWeight: FontWeight.w600))))));
  void likListe() {
    showModalBottomSheet(
        context: context,
        backgroundColor: card,
        builder: (_) => liqs.isEmpty
            ? const Center(child: Text('Henüz likidasyon gelmedi'))
            : ListView(
                children: liqs
                    .map((l) => ListTile(
                        title: Text(
                            '${l.longLiq ? 'LONG' : 'SHORT'} likidasyonu  ${f(l.price)}',
                            style: TextStyle(
                                color:
                                    l.longLiq ? Colors.orange : Colors.cyan)),
                        subtitle: Text(
                            'Saat ${saat(l.zaman)}:${iki(l.zaman.second)}'),
                        trailing: Text('${f(l.usd)} \$')))
                    .toList()));
  }
  String sayac(bool hedef) {
  var kazanc = 0, n = 0;
  var net = 0.0;
  for (final s in sigs) {
    final risk = (s.entry - s.sl).abs();
    final tp = hedef ? s.tp2 : s.tp1;
    for (final c in cs.where((c) => c.t > s.t)) {
      final kayip = s.long ? c.l <= s.sl : c.h >= s.sl;
      final kar = s.long ? c.h >= tp : c.l <= tp;
      if (!kayip && !kar) continue;
      n++;
      if (!kayip) kazanc++;
      net += (kayip ? -1 : (tp - s.entry).abs() / risk) - s.entry * 0.001 / risk;
      break;
    }
  }
  return n == 0 ? 'veri yok' : '$kazanc/$n  net ${net.toStringAsFixed(1)}R';
  }
  void gecmis() {
    showModalBottomSheet(
        context: context,
        backgroundColor: card,
        builder: (_) => ListView(
            children: sigs.reversed.map((s) {
              final t = DateTime.fromMillisecondsSinceEpoch(s.t);
              return ListTile(
                  title: Text('${s.long ? 'LONG' : 'SHORT'}  ${f(s.entry)}',
                      style: TextStyle(color: s.long ? up : down)),
                  subtitle: Text(
                      'SL ${f(s.sl)}  TP1 ${f(s.tp1)}  Hedef ${f(s.tp2)}'),
                  trailing: Text('${t.day}/${t.month} ${saat(t)}'));
            }).toList()));
  }

  @override
  Widget build(BuildContext context) {
    if (cs.isEmpty) {
      return Scaffold(backgroundColor: bg, body: Center(child: Text(durum)));
    }
    final price = cs.last.c;
    final ilk = cs[math.max(0, cs.length - adet)].o;
    final deg = (price - ilk) / ilk * 100;
    final s = sigs.isEmpty ? null : sigs.last;
    return Scaffold(
      backgroundColor: bg,
      body: SafeArea(
          child: Column(children: [
        Padding(
            padding: const EdgeInsets.all(12),
            child: Row(children: [
              Padding(
    padding: const EdgeInsets.only(right: 10),
    child: Image.asset('icon.png', width: 44, height: 44)),
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('BTCUSDT · $tf mum', style: const TextStyle(color: soft)),
                Text(price.toStringAsFixed(1),
                    style: TextStyle(
                        color: deg >= 0 ? up : down,
                        fontSize: 30,
                        fontWeight: FontWeight.bold)),
              ]),
              const Spacer(),
              Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text('Değişim: ${deg.toStringAsFixed(2)}%',
                    style: TextStyle(color: deg >= 0 ? up : down)),
                Text('Servis: $servis',
                    style: const TextStyle(color: soft, fontSize: 11)),
              ]),
            ])),
        Row(children: [
          for (final t in ['1m', '5m', '15m', '1h', '4h','1M'])
            dugme(t, t == tf, () => sec(t)),
          dugme('Onay', onay, () {
  onay = !onay;
  sec(tf);
}),
        ]),
            Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Text('TP1: ${sayac(false)}\nHedef: ${sayac(true)}',
        style: const TextStyle(color: gold, fontSize: 12))),
        Expanded(
            child: GestureDetector(
                behavior: HitTestBehavior.opaque,
              onLongPressStart: (d) => setState(() => imlec = d.localPosition),
onLongPressMoveUpdate: (d) => setState(() => imlec = d.localPosition),
onLongPressEnd: (_) => setState(() => imlec = null),
              onDoubleTap: () => setState(() { olcek = 1.0; kaydir = 0; }),
                onScaleStart: (_) => baz = adet,
                onScaleUpdate: (d) {
                  if (d.pointerCount < 2) {
                    if (d.localFocalPoint.dx <= MediaQuery.of(context).size.width - 70) {
  birikim += d.focalPointDelta.dx;
  final en = (MediaQuery.of(context).size.width - 56) / adet;
  final n = (birikim / en).truncate();
  if (n != 0) {
    birikim -= n * en;
    setState(() => kaydir = (kaydir + n).clamp(0, math.max(0, cs.length - adet)));
  }
                    }
  if (d.localFocalPoint.dx > MediaQuery.of(context).size.width - 70) {
    setState(() => olcek =
        (olcek * math.exp(d.focalPointDelta.dy / 150)).clamp(0.3, 5.0));
  }
  return;
}
                  setState(
                      () => adet = (baz / d.scale).round().clamp(20, 200));
                },
                child: CustomPaint(
                    size: Size.infinite,
                    painter: Chart(cs, sigs, likit ? liqs : [],
                        cizgi ? s : null, adet)))),
        if (s != null)
          Container(
              margin: const EdgeInsets.all(8),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                  color: card,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: s.long ? up : down)),
              child: Row(children: [
                Text(s.long ? 'LONG' : 'SHORT',
                    style: TextStyle(
                        color: s.long ? up : down,
                        fontSize: 18,
                        fontWeight: FontWeight.bold)),
                kutu('Giriş', s.entry, Colors.white),
                kutu('SL', s.sl, down),
                kutu('TP1', s.tp1, up),
                kutu('Hedef', s.tp2, up),
              ])),
        Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
            child: Row(children: [
              dugme('TP / SL', cizgi, () => setState(() => cizgi = !cizgi)),
              dugme('Lik. (${liqs.length})' , liqs.isNotEmpty, likListe),
              dugme('Sinyaller', false, gecmis),
              dugme('Demo', false, () => Navigator.push(context, MaterialPageRoute(builder: (_) => DemoSayfa(sigs.isEmpty ? 0.01 : (sigs.last.entry - sigs.last.sl).abs() / sigs.last.entry)))),
              dugme('Dalga', dalga, () => setState(() => dalga = !dalga)),
            ])),
      ])),
    );
  }
}

class Chart extends CustomPainter {
  final List<Candle> cs;
  final List<Sig> sigs;
  final List<Liq> liqs;
  final Sig? s;
  final int adet;
  Chart(this.cs, this.sigs, this.liqs, this.s, this.adet);

  void yaz(Canvas cv, String t, Offset o, Color renk, [Color? zemin]) {
    final p = TextPainter(
        text: TextSpan(
            text: t,
            style:
                TextStyle(color: renk, fontSize: 11, backgroundColor: zemin)),
        textDirection: TextDirection.ltr)
      ..layout();
    p.paint(cv, o);
  }

  @override
  void paint(Canvas cv, Size sz) {
    final bit = math.max(math.min(adet, cs.length), cs.length - kaydir);
final v = cs.sublist(math.max(0, bit - adet), bit);
    var hi = v.map((e) => e.h).reduce(math.max);
var lo = v.map((e) => e.l).reduce(math.min);
if (s != null && kaydir == 0) {
  for (final p in [s!.sl, s!.tp2]) {
    hi = math.max(hi, p);
    lo = math.min(lo, p);
  }
}
final son60 = cs.sublist(math.max(0, cs.length - 60));
final ort = son60.map((e) => e.c).reduce((a, b) => a + b) / son60.length;
if (kaydir == 0) hi = math.max(hi, ort * 1.011);
if (kaydir == 0) lo = math.min(lo, ort * 0.989);
    final pad = (hi - lo) * 0.06 + 1;
    hi += pad;
    lo -= pad;
    final orta = (hi + lo) / 2, yari = (hi - lo) / 2 * olcek;
hi = orta + yari;
lo = orta - yari;
cv.clipRect(Offset.zero & sz);
    final gen = sz.width - 56;
    final boy = sz.height - 18;
    final w = gen / v.length;
    double y(double p) => boy * (hi - p) / (hi - lo);
    void cizgi(double p, Color renk, [double k = 1]) => cv.drawLine(
        Offset(0, y(p)),
        Offset(gen, y(p)),
        Paint()
          ..color = renk
          ..strokeWidth = k);

    for (var i = 0; i <= 5; i++) {
      final p = lo + (hi - lo) * i / 5;
      cizgi(p, Colors.white10);
      yaz(cv, f(p), Offset(gen + 6, y(p) - 7), soft);
    }
    final adim = math.max(1, v.length ~/ 4);
    for (var i = 0; i < v.length; i += adim) {
      final t = DateTime.fromMillisecondsSinceEpoch(v[i].t);
      final uzun = v.last.t - v.first.t > 86400000;
      yaz(cv, uzun ? '${t.day}/${t.month} ${saat(t)}' : saat(t),
          Offset(i * w, boy + 3), soft);
    }
    for (final l in liqs) {
      if (l.price < lo || l.price > hi) continue;
      cizgi(
          l.price,
          (l.longLiq ? Colors.orange : Colors.cyan).withOpacity(0.45),
          (l.usd / 50000).clamp(1.0, 6.0));
    }
    var ustte = 0, altta = 0;
    for (final k in [10, 20, 25, 50, 100]) {
      for (final yon in [1, -1]) {
        final p = ort * (1 + yon * (1 / k - 0.004));
        final fark = (p - v.last.c) / v.last.c * 100;
        final renk = yon > 0 ? Colors.cyan : Colors.orange;
        double yy;
        if (p > hi) {
          yy = 4.0 + 14 * ustte++;
        } else if (p < lo) {
          yy = boy - 16 - 14 * altta++;
        } else {
          cizgi(p, renk.withOpacity(0.18), 8);
          yy = y(p) - 7;
        }
        yaz(cv, '${k}x ${f(p)}', Offset(gen - 66, yy), renk);
      }
    }
   if (dalga) {
  var a = cs.first.c, b = cs.first.c;
  final bas = bit - v.length;
  double? px, pa, pb;
  for (var i = 0; i < bit; i++) {
    a = cs[i].c * 0.2 + a * 0.8;
    b = cs[i].c * (2 / 22) + b * (20 / 22);
    if (i < bas) continue;
    final x = (i - bas) * w + w / 2;
    if (px != null) {
      final yol = Path()
        ..moveTo(px, y(pa!))
        ..lineTo(x, y(a))
        ..lineTo(x, y(b))
        ..lineTo(px, y(pb!))
        ..close();
      cv.drawPath(yol, Paint()..color = (a > b ? up : down).withOpacity(0.3));
    }
    px = x;
    pa = a;
    pb = b;
  }
   } 
    final kova = <int, double>{};
final dilim = v.last.c * 0.0025;
var dip = double.infinity, tepe = 0.0;
void ekle(double p, double m) =>
    kova.update((p / dilim).floor(), (a) => a + m, ifAbsent: () => m);
for (var i = cs.length - 1; i >= 0; i--) {
  final c = cs[i];
  final g = (c.h + c.l + c.c) / 3;
  for (final k in [10, 20, 25, 50, 100]) {
    final alt = g * (1 - 1 / k + 0.004), ust = g * (1 + 1 / k - 0.004);
    if (alt < dip) ekle(alt, c.v);
    if (ust > tepe) ekle(ust, c.v);
  }
  dip = math.min(dip, c.l);
  tepe = math.max(tepe, c.h);
}
final enCok = kova.values.fold(0.0, math.max);
kova.forEach((k, m) {
  final oran = enCok == 0 ? 0.0 : m / enCok;
  final p = (k + 0.5) * dilim;
  if (oran < 0.45 || p > hi || p < lo) return;
  cv.drawRect(Rect.fromLTRB(0, y((k + 1) * dilim), gen, y(k * dilim)),
      Paint()..color = gold.withOpacity(0.05 + 0.3 * oran));
  if (oran > 0.8) yaz(cv, 'YOĞUN ${f(p)}', Offset(60, y(p) - 7), gold);
});
    for (var i = 0; i < v.length; i++) {
      final c = v[i];
      final p = Paint()
        ..color = c.c >= c.o ? up : down
        ..strokeWidth = 1;
      final x = i * w + w / 2;
      cv.drawLine(Offset(x, y(c.h)), Offset(x, y(c.l)), p);
      cv.drawRect(
          Rect.fromLTRB(i * w + w * 0.15, y(math.max(c.o, c.c)),
              (i + 1) * w - w * 0.15, y(math.min(c.o, c.c)) + 1),
          p);
       for (final g in sigs.where((g) => g.t == c.t)) {
  final d = g.long ? 1.0 : -1.0;
  final uc = g.long ? y(c.l) + 4 : y(c.h) - 4;
  final ok = Path()
    ..moveTo(x, uc)
    ..lineTo(x - 9, uc + d * 12)
    ..lineTo(x - 3, uc + d * 12)
    ..lineTo(x - 3, uc + d * 22)
    ..lineTo(x + 3, uc + d * 22)
    ..lineTo(x + 3, uc + d * 12)
    ..lineTo(x + 9, uc + d * 12)
    ..close();
  cv.drawPath(ok, Paint()..color = g.long ? up : down);
}
    }
    if (s != null) {
      final lines = {
        'Giriş': [s!.entry, Colors.white],
        'SL': [s!.sl, down],
        'TP1': [s!.tp1, up],
        'Hedef': [s!.tp2, up],
      };
      lines.forEach((ad, d) {
        final p = d[0] as double, renk = d[1] as Color;
        cizgi(p, renk.withOpacity(0.7));
        yaz(cv, ad, Offset(4, y(p) - 14), renk);
      });
    }
    final dokunus = <List<double>>[];
for (var i = math.max(3, bit - 200); i < bit - 3; i++) {
  final komsu = cs.sublist(i - 3, i + 4);
  for (final p in [
    if (cs[i].h == komsu.map((e) => e.h).reduce(math.max)) cs[i].h,
    if (cs[i].l == komsu.map((e) => e.l).reduce(math.min)) cs[i].l,
  ]) {
    final j = dokunus.indexWhere((d) => (d[0] - p).abs() / p < 0.002);
    if (j < 0) {
      dokunus.add([p, 1]);
    } else {
      dokunus[j][0] = (dokunus[j][0] * dokunus[j][1] + p) / (dokunus[j][1] + 1);
      dokunus[j][1]++;
    }
  }
}
final guncel = cs.last.c;
for (final direnc in [true, false]) {
  final liste = dokunus
      .where((d) => d[1] >= 2 && (direnc ? d[0] > guncel : d[0] < guncel))
      .toList()
    ..sort((a, b) => (a[0] - guncel).abs().compareTo((b[0] - guncel).abs()));
  for (final d in liste.take(2)) {
    final p = d[0];
    if (p > hi || p < lo) continue;
    final renk = direnc ? down : up;
    cv.drawLine(Offset(0, y(p)), Offset(gen, y(p)),
        Paint()..color = renk.withOpacity(0.45));
    yaz(cv, '${direnc ? 'DİR' : 'DES'} ${f(p)}', Offset(gen + 1, y(p) - 7),
        Colors.white, renk);
  }
}
    if (imlec != null) {
  final ix = (imlec!.dx / w).floor().clamp(0, v.length - 1);
  final c = v[ix];
  final px = ix * w + w / 2;
  final py = imlec!.dy.clamp(0.0, boy);
  final kalem = Paint()..color = Colors.white54;
  cv.drawLine(Offset(px, 0), Offset(px, boy), kalem);
  cv.drawLine(Offset(0, py), Offset(gen, py), kalem);
  yaz(cv, ' ${f(hi - py / boy * (hi - lo))} ', Offset(gen + 2, py - 7),
      Colors.black, Colors.white);
  final t = DateTime.fromMillisecondsSinceEpoch(c.t);
  yaz(cv, ' ${t.day}/${t.month} ${saat(t)}  A ${f(c.o)}  Y ${f(c.h)}  D ${f(c.l)}  K ${f(c.c)} ',
      const Offset(4, 4), Colors.black, Colors.white);
    }
    final son = cs.last.c;
    cizgi(son, gold.withOpacity(0.6));
    yaz(cv, ' ${f(son)} ', Offset(gen + 2, y(son) - 7), Colors.black, gold);
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => true;
}

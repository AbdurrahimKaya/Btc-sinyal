import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class Demo extends ChangeNotifier {
  double bakiye = 1000, fiyat = 0, giris = 0, sl = 0, tp = 0, liq = 0, marj = 0;
  int yon = 0, x = 10;
  List<String> gecmis = [];

  double get kz => yon == 0 ? 0 : yon * (fiyat - giris) / giris * marj * x - marj * x * 0.001;

  Future<void> yukle() async {
    final p = await SharedPreferences.getInstance();
    bakiye = p.getDouble('bakiye') ?? 1000;
    giris = p.getDouble('giris') ?? 0;
    sl = p.getDouble('sl') ?? 0;
    tp = p.getDouble('tp') ?? 0;
    liq = p.getDouble('liq') ?? 0;
    marj = p.getDouble('marj') ?? 0;
    yon = p.getInt('yon') ?? 0;
    x = p.getInt('x') ?? 10;
    gecmis = p.getStringList('gecmis') ?? [];
    notifyListeners();
  }

  Future<void> kaydet() async {
    final p = await SharedPreferences.getInstance();
    final d = {'bakiye': bakiye, 'giris': giris, 'sl': sl, 'tp': tp, 'liq': liq, 'marj': marj};
    for (final e in d.entries) {
      await p.setDouble(e.key, e.value);
    }
    await p.setInt('yon', yon);
    await p.setInt('x', x);
    await p.setStringList('gecmis', gecmis);
  }

  void tik(double f) {
    fiyat = f;
    if (yon != 0) {
      if (yon * (f - liq) <= 0) {
        kapat('LIKIT');
      } else if (yon * (f - sl) <= 0) {
        kapat('SL');
      } else if (yon * (f - tp) >= 0) {
        kapat('TP');
      }
    }
    notifyListeners();
  }

  void ac(int y, double m, int k, double risk) {
    if (yon != 0 || fiyat == 0 || m > bakiye) return;
    yon = y;
    marj = m;
    x = k;
    giris = fiyat;
    sl = fiyat * (1 - y * risk);
    tp = fiyat * (1 + y * risk * 3);
    liq = fiyat * (1 - y * (1 / k - 0.004));
    kaydet();
    notifyListeners();
  }

  void kapat(String neden) {
    if (yon == 0) return;
    final sonuc = neden == 'LIKIT' || kz < -marj ? -marj : kz;
    bakiye += sonuc;
    gecmis.insert(0, '${yon > 0 ? 'LONG' : 'SHORT'} ${x}x  $neden  ${sonuc.toStringAsFixed(2)} \$');
    yon = 0;
    kaydet();
    notifyListeners();
  }

  void sifirla() {
    yon = 0;
    bakiye = 1000;
    gecmis = [];
    kaydet();
    notifyListeners();
  }
}

final demo = Demo();

class DemoSayfa extends StatefulWidget {
  final double risk;
  const DemoSayfa(this.risk, {super.key});
  @override
  State<DemoSayfa> createState() => _DemoSayfaState();
}

class _DemoSayfaState extends State<DemoSayfa> {
  double m = 100;
  int k = 10;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Demo İşlem')),
      body: ListenableBuilder(
          listenable: demo,
          builder: (_, __) => ListView(padding: const EdgeInsets.all(16), children: [
                Text('Bakiye: ${demo.bakiye.toStringAsFixed(2)} \$',
                    style: const TextStyle(fontSize: 26)),
                Text('BTC: ${demo.fiyat.toStringAsFixed(1)}'),
                const SizedBox(height: 16),
                if (demo.yon == 0) ...[
                  const Text('Teminat (\$)'),
                  Wrap(spacing: 8, children: [
                    for (final v in [50.0, 100.0, 250.0])
                      ChoiceChip(
                          label: Text('${v.toInt()}'),
                          selected: m == v,
                          onSelected: (_) => setState(() => m = v)),
                  ]),
                  const Text('Kaldıraç'),
                  Wrap(spacing: 8, children: [
                    for (final v in [5, 10, 20, 50])
                      ChoiceChip(
                          label: Text('${v}x'),
                          selected: k == v,
                          onSelected: (_) => setState(() => k = v)),
                  ]),
                  Row(children: [
                    for (final y in [1, -1])
                      Expanded(
                          child: Padding(
                              padding: const EdgeInsets.all(4),
                              child: FilledButton(
                                  style: FilledButton.styleFrom(
                                      backgroundColor: y > 0 ? Colors.green : Colors.red),
                                  onPressed: () => demo.ac(y, m, k, widget.risk),
                                  child: Text(y > 0 ? 'LONG' : 'SHORT')))),
                  ]),
                ] else ...[
                  Text('${demo.yon > 0 ? 'LONG' : 'SHORT'} ${demo.x}x  Giriş ${demo.giris.toStringAsFixed(0)}'),
                  Text('SL ${demo.sl.toStringAsFixed(0)}  TP ${demo.tp.toStringAsFixed(0)}  Likit ${demo.liq.toStringAsFixed(0)}'),
                  Text('K/Z: ${demo.kz.toStringAsFixed(2)} \$',
                      style: TextStyle(fontSize: 22, color: demo.kz >= 0 ? Colors.green : Colors.red)),
                  FilledButton(onPressed: () => demo.kapat('ELLE'), child: const Text('Kapat')),
                ],
                const Divider(),
                for (final g in demo.gecmis) Text(g),
                TextButton(onPressed: demo.sifirla, child: const Text('Bakiyeyi sıfırla')),
              ])),
    );
  }
}

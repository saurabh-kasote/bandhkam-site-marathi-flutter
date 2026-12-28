import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

typedef RowMap = Map<String, dynamic>;

const List<String> kPrefilledRented = [
  'प्लेट',
  'शिखंजे',
  'जॅक',
  'स्पॅन',
  'छोटे मशीन',
];
const List<String> kPrefilledPurchased = [
  'Plywood',
  'फळी आणि पट्टी',
  'बांबू',
];
const List<String> kDefaultSites = [
  'स्टोअर रूम',
  'कोल्हापूर साईट',
  'पुणे साईट',
];

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const BandhkamSiteApp());
}

class BandhkamSiteApp extends StatelessWidget {
  const BandhkamSiteApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'BandhkamSite',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: Colors.blue.shade700,
      ),
      home: const HomeScreen(),
    );
  }
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen>
    with SingleTickerProviderStateMixin {
  Database? _db;
  late final TabController _tabController;

  List<String> _sites = List<String>.from(kDefaultSites);
  String _selectedFilter = 'सर्व साईट्स';

  List<RowMap> _rented = <RowMap>[];
  List<RowMap> _purchased = <RowMap>[];
  List<RowMap> _workers = <RowMap>[];

  String _rMat = kPrefilledRented.first;
  String _rSite = kDefaultSites.first;
  final _rQtyCtrl = TextEditingController(text: '1');
  final _rRateCtrl = TextEditingController(text: '0');

  String _pMat = kPrefilledPurchased.first;
  String _pSite = kDefaultSites.first;
  final _pQtyCtrl = TextEditingController(text: '1');
  final _pPriceCtrl = TextEditingController(text: '0');

  final _wNameCtrl = TextEditingController();
  String _wSite = 'कोल्हापूर साईट';
  final _wWageCtrl = TextEditingController(text: '500');

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _initDb();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _rQtyCtrl.dispose();
    _rRateCtrl.dispose();
    _pQtyCtrl.dispose();
    _pPriceCtrl.dispose();
    _wNameCtrl.dispose();
    _wWageCtrl.dispose();
    _db?.close();
    super.dispose();
  }

  Future<void> _initDb() async {
    final dbPath = await getDatabasesPath();
    final path = p.join(dbPath, 'construction_site.db');
    final db = await openDatabase(
      path,
      version: 1,
      onCreate: (db, version) async {
        await db.execute(
          'CREATE TABLE sites (id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT UNIQUE NOT NULL)',
        );
        await db.execute('''
          CREATE TABLE rented (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            material TEXT NOT NULL,
            site TEXT NOT NULL,
            rate REAL DEFAULT 0,
            qty REAL DEFAULT 1,
            date_taken TEXT,
            status TEXT DEFAULT 'चालू'
          )
        ''');
        await db.execute('''
          CREATE TABLE purchased (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            material TEXT NOT NULL,
            site TEXT NOT NULL,
            qty REAL DEFAULT 1,
            date_bought TEXT,
            unit_price REAL DEFAULT 0
          )
        ''');
        await db.execute('''
          CREATE TABLE workers (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            name TEXT NOT NULL,
            role TEXT DEFAULT 'मजूर',
            site TEXT NOT NULL,
            wage REAL DEFAULT 0,
            present INTEGER DEFAULT 1
          )
        ''');
        for (final s in kDefaultSites) {
          await db.insert('sites', {'name': s},
              conflictAlgorithm: ConflictAlgorithm.ignore);
        }
      },
    );
    _db = db;
    await _refreshAll();
  }

  double _safeDouble(String text, {double fallback = 0}) {
    final cleaned = text.trim();
    if (cleaned.isEmpty) return fallback;
    return double.tryParse(cleaned) ?? fallback;
  }

  String _today() {
    final now = DateTime.now();
    return '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
  }

  Future<void> _refreshAll() async {
    final db = _db;
    if (db == null) return;

    final siteRows = await db.query('sites', orderBy: 'id');
    final sites = siteRows.map((e) => e['name'] as String).toList();
    if (sites.isEmpty) sites.addAll(kDefaultSites);

    final whereClause = _selectedFilter == 'सर्व साईट्स' ? null : 'site = ?';
    final whereArgs =
        _selectedFilter == 'सर्व साईट्स' ? null : [_selectedFilter];

    final rented = await db.query('rented',
        where: whereClause, whereArgs: whereArgs, orderBy: 'id DESC');
    final purchased = await db.query('purchased',
        where: whereClause, whereArgs: whereArgs, orderBy: 'id DESC');
    final workers = await db.query('workers',
        where: whereClause, whereArgs: whereArgs, orderBy: 'id DESC');

    if (!mounted) return;
    setState(() {
      _sites = sites;
      if (_selectedFilter != 'सर्व साईट्स' &&
          !_sites.contains(_selectedFilter)) {
        _selectedFilter = 'सर्व साईट्स';
      }
      if (!_sites.contains(_rSite)) _rSite = _sites.first;
      if (!_sites.contains(_pSite)) _pSite = _sites.first;
      if (!_sites.contains(_wSite)) _wSite = _sites.first;
      _rented = rented;
      _purchased = purchased;
      _workers = workers;
    });
  }

  Future<void> _showAddSiteDialog() async {
    final ctrl = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('नवीन साईट जोडा'),
        content: TextField(
          controller: ctrl,
          decoration: const InputDecoration(hintText: 'साईटचे नाव'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('रद्द करा')),
          FilledButton(
            onPressed: () async {
              final name = ctrl.text.trim();
              if (name.isNotEmpty && _db != null) {
                await _db!.insert('sites', {'name': name},
                    conflictAlgorithm: ConflictAlgorithm.ignore);
                await _refreshAll();
              }
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('जतन करा'),
          ),
        ],
      ),
    );
    ctrl.dispose();
  }

  Future<void> _deleteSelectedSite() async {
    if (_selectedFilter == 'सर्व साईट्स' || _selectedFilter == 'स्टोअर रूम') {
      return;
    }
    final db = _db;
    if (db == null) return;
    await db.delete('sites', where: 'name = ?', whereArgs: [_selectedFilter]);
    await db.delete('rented', where: 'site = ?', whereArgs: [_selectedFilter]);
    await db
        .delete('purchased', where: 'site = ?', whereArgs: [_selectedFilter]);
    await db.delete('workers', where: 'site = ?', whereArgs: [_selectedFilter]);
    _selectedFilter = 'सर्व साईट्स';
    await _refreshAll();
  }

  @override
  Widget build(BuildContext context) {
    final filterOptions = <String>['सर्व साईट्स', ..._sites];
    return Scaffold(
      appBar: AppBar(
        title: const Text('बांधकाम साईट व्यवस्थापन'),
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(text: 'भाड्याचे'),
            Tab(text: 'विकत'),
            Tab(text: 'कामगार'),
          ],
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(8.0),
            child: Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    value: filterOptions.contains(_selectedFilter)
                        ? _selectedFilter
                        : 'सर्व साईट्स',
                    decoration: const InputDecoration(
                      labelText: 'साईट फिल्टर',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    items: filterOptions
                        .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                        .toList(),
                    onChanged: (val) async {
                      if (val == null) return;
                      setState(() => _selectedFilter = val);
                      await _refreshAll();
                    },
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton.tonal(
                  onPressed: _showAddSiteDialog,
                  child: const Text('+ साईट'),
                ),
                const SizedBox(width: 6),
                IconButton.filledTonal(
                  onPressed: (_selectedFilter == 'सर्व साईट्स' ||
                          _selectedFilter == 'स्टोअर रूम')
                      ? null
                      : _deleteSelectedSite,
                  icon: const Icon(Icons.delete_outline),
                  tooltip: 'साईट डिलीट करा',
                ),
              ],
            ),
          ),
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                _buildRentedTab(),
                _buildPurchasedTab(),
                _buildWorkersTab(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRentedTab() {
    return Column(
      children: [
        Card(
          margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: _rMat,
                        decoration: const InputDecoration(
                            labelText: 'सामान', isDense: true),
                        items: kPrefilledRented
                            .map((m) =>
                                DropdownMenuItem(value: m, child: Text(m)))
                            .toList(),
                        onChanged: (v) => setState(() => _rMat = v ?? _rMat),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: _sites.contains(_rSite) ? _rSite : _sites.first,
                        decoration:
                            const InputDecoration(labelText: 'साईट', isDense: true),
                        items: _sites
                            .map((s) =>
                                DropdownMenuItem(value: s, child: Text(s)))
                            .toList(),
                        onChanged: (v) => setState(() => _rSite = v ?? _rSite),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _rQtyCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        decoration: const InputDecoration(
                            labelText: 'नग / प्रमाण', isDense: true),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _rRateCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        decoration: const InputDecoration(
                            labelText: 'दर (₹)', isDense: true),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: () async {
                        if (_db == null) return;
                        await _db!.insert('rented', {
                          'material': _rMat,
                          'site': _rSite,
                          'qty': _safeDouble(_rQtyCtrl.text, fallback: 1),
                          'rate': _safeDouble(_rRateCtrl.text, fallback: 0),
                          'date_taken': _today(),
                          'status': 'चालू',
                        });
                        await _refreshAll();
                      },
                      child: const Text('जोडा'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: () async {
                if (_db == null) return;
                await _db!
                    .delete('rented', where: 'status = ?', whereArgs: ['परत केले']);
                await _refreshAll();
              },
              icon: const Icon(Icons.cleaning_services_outlined, size: 18),
              label: const Text('परत केलेले हटवा'),
            ),
          ),
        ),
        Expanded(
          child: ListView.builder(
            itemCount: _rented.length,
            itemBuilder: (ctx, i) {
              final item = _rented[i];
              final qty = (item['qty'] as num?)?.toDouble() ?? 1;
              final rate = (item['rate'] as num?)?.toDouble() ?? 0;
              final status = item['status'] as String? ?? 'चालू';
              return ListTile(
                title: Text('${item['material']} • ${item['site']}'),
                subtitle: Text(
                    'नग: $qty | ₹${(qty * rate).toStringAsFixed(0)} | $status'),
                trailing: Wrap(
                  spacing: 4,
                  children: [
                    TextButton(
                      onPressed: () async {
                        final next = status == 'चालू' ? 'परत केले' : 'चालू';
                        await _db?.update('rented', {'status': next},
                            where: 'id = ?', whereArgs: [item['id']]);
                        await _refreshAll();
                      },
                      child: Text(status == 'चालू' ? 'परत' : 'चालू'),
                    ),
                    IconButton(
                      icon: const Icon(Icons.delete, color: Colors.redAccent),
                      onPressed: () async {
                        await _db?.delete('rented',
                            where: 'id = ?', whereArgs: [item['id']]);
                        await _refreshAll();
                      },
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildPurchasedTab() {
    final total = _purchased.fold<double>(
      0,
      (sum, row) =>
          sum +
          (((row['qty'] as num?)?.toDouble() ?? 1) *
              ((row['unit_price'] as num?)?.toDouble() ?? 0)),
    );
    return Column(
      children: [
        Card(
          margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: _pMat,
                        decoration: const InputDecoration(
                            labelText: 'सामान', isDense: true),
                        items: kPrefilledPurchased
                            .map((m) =>
                                DropdownMenuItem(value: m, child: Text(m)))
                            .toList(),
                        onChanged: (v) => setState(() => _pMat = v ?? _pMat),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: _sites.contains(_pSite) ? _pSite : _sites.first,
                        decoration:
                            const InputDecoration(labelText: 'साईट', isDense: true),
                        items: _sites
                            .map((s) =>
                                DropdownMenuItem(value: s, child: Text(s)))
                            .toList(),
                        onChanged: (v) => setState(() => _pSite = v ?? _pSite),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _pQtyCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        decoration: const InputDecoration(
                            labelText: 'नग / प्रमाण', isDense: true),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _pPriceCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        decoration: const InputDecoration(
                            labelText: 'किंमत (₹)', isDense: true),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: () async {
                        if (_db == null) return;
                        await _db!.insert('purchased', {
                          'material': _pMat,
                          'site': _pSite,
                          'qty': _safeDouble(_pQtyCtrl.text, fallback: 1),
                          'unit_price':
                              _safeDouble(_pPriceCtrl.text, fallback: 0),
                          'date_bought': _today(),
                        });
                        await _refreshAll();
                      },
                      child: const Text('जोडा'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Align(
            alignment: Alignment.centerRight,
            child: Text(
              'एकूण: ₹${total.toStringAsFixed(0)}',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
          ),
        ),
        Expanded(
          child: ListView.builder(
            itemCount: _purchased.length,
            itemBuilder: (ctx, i) {
              final item = _purchased[i];
              final qty = (item['qty'] as num?)?.toDouble() ?? 1;
              final price = (item['unit_price'] as num?)?.toDouble() ?? 0;
              return ListTile(
                title: Text('${item['material']} • ${item['site']}'),
                subtitle:
                    Text('नग: $qty | एकूण: ₹${(qty * price).toStringAsFixed(0)}'),
                trailing: IconButton(
                  icon: const Icon(Icons.delete, color: Colors.redAccent),
                  onPressed: () async {
                    await _db?.delete('purchased',
                        where: 'id = ?', whereArgs: [item['id']]);
                    await _refreshAll();
                  },
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildWorkersTab() {
    return Column(
      children: [
        Card(
          margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Column(
              children: [
                TextField(
                  controller: _wNameCtrl,
                  decoration: const InputDecoration(
                      labelText: 'कामगाराचे नाव', isDense: true),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: _sites.contains(_wSite) ? _wSite : _sites.first,
                        decoration:
                            const InputDecoration(labelText: 'साईट', isDense: true),
                        items: _sites
                            .map((s) =>
                                DropdownMenuItem(value: s, child: Text(s)))
                            .toList(),
                        onChanged: (v) => setState(() => _wSite = v ?? _wSite),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _wWageCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        decoration: const InputDecoration(
                            labelText: 'मजुरी (₹)', isDense: true),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: () async {
                        final name = _wNameCtrl.text.trim();
                        if (name.isEmpty || _db == null) return;
                        await _db!.insert('workers', {
                          'name': name,
                          'site': _wSite,
                          'wage': _safeDouble(_wWageCtrl.text, fallback: 0),
                          'present': 1,
                        });
                        _wNameCtrl.clear();
                        await _refreshAll();
                      },
                      child: const Text('जोडा'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        Expanded(
          child: ListView.builder(
            itemCount: _workers.length,
            itemBuilder: (ctx, i) {
              final item = _workers[i];
              final present = (item['present'] as int? ?? 1) == 1;
              final wage = (item['wage'] as num?)?.toDouble() ?? 0;
              return ListTile(
                title: Text('${item['name']} • ${item['site']}'),
                subtitle: Text(
                    'मजुरी: ₹${wage.toStringAsFixed(0)} | ${present ? 'उपस्थित' : 'अनुपस्थित'}'),
                trailing: Wrap(
                  spacing: 4,
                  children: [
                    TextButton(
                      onPressed: () async {
                        await _db?.update(
                          'workers',
                          {'present': present ? 0 : 1},
                          where: 'id = ?',
                          whereArgs: [item['id']],
                        );
                        await _refreshAll();
                      },
                      child: const Text('हजेरी'),
                    ),
                    IconButton(
                      icon: const Icon(Icons.delete, color: Colors.redAccent),
                      onPressed: () async {
                        await _db?.delete('workers',
                            where: 'id = ?', whereArgs: [item['id']]);
                        await _refreshAll();
                      },
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

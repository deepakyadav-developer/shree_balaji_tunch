import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

class LiveMcx extends StatefulWidget {
  const LiveMcx({super.key});

  @override
  State<LiveMcx> createState() => _LiveMcxState();
}

class McxItem {
  final String symb;
  final String expiry;
  final String rate;
  final String buy;
  final String sell;
  final String chg;
  final String chgper;
  final String open;
  final String close;
  final String high;
  final String low;

  McxItem({
    required this.symb,
    required this.expiry,
    required this.rate,
    required this.buy,
    required this.sell,
    required this.chg,
    required this.chgper,
    required this.open,
    required this.close,
    required this.high,
    required this.low,
  });

  factory McxItem.fromJson(Map<String, dynamic> json) {
    return McxItem(
      symb: (json['symb'] ?? '').toString().trim(),
      expiry: (json['expiry'] ?? '').toString().trim(),
      rate: (json['rate'] ?? '0').toString().trim(),
      buy: (json['buy'] ?? '0').toString().trim(),
      sell: (json['sell'] ?? '0').toString().trim(),
      chg: (json['chg'] ?? '0').toString().trim(),
      chgper: (json['chgper'] ?? 'na').toString().trim(),
      open: (json['open'] ?? '0').toString().trim(),
      close: (json['close'] ?? '0').toString().trim(),
      high: (json['high'] ?? '0').toString().trim(),
      low: (json['low'] ?? '0').toString().trim(),
    );
  }

  DateTime? get parsedExpiry {
    if (expiry == '-' || expiry.isEmpty) return null;
    try {
      final parts = expiry.split('-');
      if (parts.length != 3) return null;
      int day = int.parse(parts[0]);
      final monthMap = {
        'jan': 1, 'feb': 2, 'mar': 3, 'apr': 4, 'may': 5, 'jun': 6,
        'jul': 7, 'aug': 8, 'sep': 9, 'oct': 10, 'nov': 11, 'dec': 12
      };
      int? month = monthMap[parts[1].toLowerCase()];
      if (month == null) return null;
      int year = int.parse(parts[2]);
      if (year < 100) year += 2000;
      return DateTime(year, month, day, 23, 59, 59);
    } catch (_) {
      return null;
    }
  }

  /// Automatic Rollover Check:
  /// For MCX, trading in near month contracts closes 2 days before the expiry date (tender period cutoff).
  /// For example, for 04-Dec-26, tender cut-off is 02-Dec-26.
  /// After cut-off, this returns false and the next active contract:
  /// - Gold rolls over to 05-Feb-27 (Feb 2027)
  /// - Silver rolls over strictly to 05-Mar-27 (5 Mar 2027, as MCX Silver has NO February contract).
  bool get isContractActive {
    final exp = parsedExpiry;
    if (exp == null) return true; // Spot contracts always active
    final cutoff = DateTime(exp.year, exp.month, exp.day - 2, 23, 59, 59);
    return DateTime.now().isBefore(cutoff);
  }
}

class _LiveMcxState extends State<LiveMcx> with AutomaticKeepAliveClientMixin {
  List<McxItem> _items = [];
  bool _isLoading = true;
  String? _errorMessage;
  Timer? _pollingTimer;
  String _lastUpdated = '';

  // API endpoint details provided by the user
  static const String _apiUrl = 'https://liveapi.uk/com/mlin99/index.php';
  static const Map<String, String> _headers = {
    'accept': 'application/json, text/plain, */*',
    'accept-language': 'en-US,en;q=0.5',
    'origin': 'https://mcxlive.in',
    'referer': 'https://mcxlive.in/',
    'user-agent':
        'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/158.0.0.0 Safari/537.36',
  };

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _fetchMcxData();
    // Auto-refresh every 3 seconds for live streaming prices
    _pollingTimer = Timer.periodic(const Duration(seconds: 3), (timer) {
      if (mounted) {
        _fetchMcxData(isBackground: true);
      }
    });
  }

  @override
  void dispose() {
    _pollingTimer?.cancel();
    super.dispose();
  }

  Future<void> _fetchMcxData({bool isBackground = false}) async {
    if (!isBackground && _items.isEmpty) {
      setState(() => _isLoading = true);
    }

    try {
      final response = await http
          .get(Uri.parse(_apiUrl), headers: _headers)
          .timeout(const Duration(seconds: 8));

      if (response.statusCode == 200) {
        final dynamic decoded = jsonDecode(response.body);
        if (decoded is List) {
          final List<McxItem> parsedList =
              decoded.map((item) => McxItem.fromJson(item)).toList();

          if (mounted) {
            final now = DateTime.now();
            final timeStr =
                "${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}";

            setState(() {
              _items = parsedList;
              _isLoading = false;
              _errorMessage = null;
              _lastUpdated = timeStr;
            });
          }
        }
      } else {
        if (!isBackground && mounted) {
          setState(() {
            _errorMessage = 'Server responded with code: ${response.statusCode}';
            _isLoading = false;
          });
        }
      }
    } catch (e) {
      if (!isBackground && mounted) {
        setState(() {
          _errorMessage = 'Live market connect error: $e';
          _isLoading = false;
        });
      }
    }
  }

  // Helper to find the active contract for a commodity with automatic rollover
  McxItem? getActiveContract(String commodity) {
    final matches = _items
        .where((item) =>
            item.symb.trim().toLowerCase() == commodity.toLowerCase() &&
            item.expiry != '-')
        .toList();

    if (matches.isEmpty) return null;

    final commLower = commodity.toLowerCase();

    // 1. For Silver: MCX has NO February contract. Next contract is strictly 05-Mar-27 (5 Mar 2027).
    if (commLower == 'silver') {
      return matches.firstWhere(
        (item) => item.isContractActive,
        orElse: () => matches.firstWhere(
          (item) => item.expiry.toLowerCase().contains('mar'),
          orElse: () => matches.last,
        ),
      );
    }

    // 2. For Gold: Next contract is 05-Feb-27 (February 2027).
    if (commLower == 'gold') {
      return matches.firstWhere(
        (item) => item.isContractActive,
        orElse: () => matches.firstWhere(
          (item) => item.expiry.toLowerCase().contains('feb'),
          orElse: () => matches.last,
        ),
      );
    }

    return matches.firstWhere(
      (item) => item.isContractActive,
      orElse: () => matches.last,
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final activeGold = getActiveContract('Gold');
    final activeSilver = getActiveContract('Silver');

    return Scaffold(
      backgroundColor: const Color(0xFF070B14),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0F172A),
        elevation: 0,
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: const Color(0xFFFFD700).withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  color: const Color(0xFFFFD700).withValues(alpha: 0.5),
                ),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.trending_up, color: Color(0xFFFFD700), size: 16),
                  SizedBox(width: 4),
                  Text(
                    'MCX',
                    style: TextStyle(
                      color: Color(0xFFFFD700),
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            const Text(
              'Live Market Terminal',
              style: TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        actions: [
          Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: const BoxDecoration(
                  color: Color(0xFF22C55E),
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: Color(0xFF22C55E),
                      blurRadius: 6,
                      spreadRadius: 2,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              const Text(
                'LIVE',
                style: TextStyle(
                  color: Color(0xFF22C55E),
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1,
                ),
              ),
              IconButton(
                icon: const Icon(Icons.refresh, color: Colors.white70, size: 20),
                onPressed: () => _fetchMcxData(),
              ),
            ],
          ),
        ],
      ),
      body: _isLoading && _items.isEmpty
          ? const Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  CircularProgressIndicator(
                    valueColor: AlwaysStoppedAnimation<Color>(Color(0xFFFFD700)),
                  ),
                  SizedBox(height: 16),
                  Text(
                    'Connecting to MCX Live feed...',
                    style: TextStyle(color: Colors.white70, fontSize: 13),
                  ),
                ],
              ),
            )
          : RefreshIndicator(
              color: const Color(0xFFFFD700),
              backgroundColor: const Color(0xFF1E293B),
              onRefresh: () => _fetchMcxData(),
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                children: [
                  // Top Summary Cards
                  if (activeGold != null || activeSilver != null)
                    Row(
                      children: [
                        if (activeGold != null)
                          Expanded(
                            child: _buildTopSummaryCard(
                              title: 'GOLD ACTIVE',
                              item: activeGold,
                              accentColor: const Color(0xFFFFD700),
                            ),
                          ),
                        if (activeGold != null && activeSilver != null)
                          const SizedBox(width: 10),
                        if (activeSilver != null)
                          Expanded(
                            child: _buildTopSummaryCard(
                              title: 'SILVER ACTIVE',
                              item: activeSilver,
                              accentColor: const Color(0xFFE2E8F0),
                            ),
                          ),
                      ],
                    ),

                  const SizedBox(height: 12),

                  // Smart Rollover Notice Banner
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          const Color(0xFF1E293B).withValues(alpha: 0.8),
                          const Color(0xFF0F172A),
                        ],
                      ),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: const Color(0xFFFFD700).withValues(alpha: 0.25),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.swap_horiz_rounded,
                          color: Color(0xFFFFD700),
                          size: 18,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Smart Expiry Rollover: 04-Dec-26 contracts auto-switch to 05-Feb-27 (Gold) & 05-Mar-27 (Silver 5 Mar) on 2 Dec.',
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.85),
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 14),

                  // Table Header bar with timestamp
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'MCX FUTURES & SPOT RATES',
                        style: TextStyle(
                          color: Colors.white70,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.5,
                        ),
                      ),
                      if (_lastUpdated.isNotEmpty)
                        Text(
                          'Last tick: $_lastUpdated',
                          style: const TextStyle(
                            color: Colors.white38,
                            fontSize: 10,
                          ),
                        ),
                    ],
                  ),

                  const SizedBox(height: 8),

                  // The Main Live Trading Data Table matching the user's screenshot
                  _buildMarketTable(),

                  const SizedBox(height: 20),

                  // Disclaimer footnote
                  Center(
                    child: Text(
                      'MCX Live Data stream provided for market guidance.\nAuto-refreshed every 3 seconds.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.35),
                        fontSize: 10,
                      ),
                    ),
                  ),
                  const SizedBox(height: 30),
                ],
              ),
            ),
    );
  }

  Widget _buildTopSummaryCard({
    required String title,
    required McxItem item,
    required Color accentColor,
  }) {
    final isPos = item.chg.startsWith('+');
    final chgColor = isPos ? const Color(0xFF22C55E) : const Color(0xFFEF4444);

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            const Color(0xFF1E293B),
            const Color(0xFF0F172A),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: accentColor.withValues(alpha: 0.3),
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                title,
                style: TextStyle(
                  color: accentColor,
                  fontWeight: FontWeight.bold,
                  fontSize: 11,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                decoration: BoxDecoration(
                  color: item.isContractActive
                      ? const Color(0xFF22C55E).withValues(alpha: 0.2)
                      : Colors.orange.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  item.expiry,
                  style: TextStyle(
                    color: item.isContractActive
                        ? const Color(0xFF22C55E)
                        : Colors.orange,
                    fontSize: 9,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '₹${item.rate}',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.w900,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Icon(
                isPos ? Icons.arrow_drop_up : Icons.arrow_drop_down,
                color: chgColor,
                size: 16,
              ),
              Text(
                '${item.chg} (${item.chgper == "na" ? "--" : item.chgper})',
                style: TextStyle(
                  color: chgColor,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'H: ${item.high} | L: ${item.low}',
            style: const TextStyle(
              color: Colors.white54,
              fontSize: 9.5,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMarketTable() {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF0F172A),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.1),
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          physics: const BouncingScrollPhysics(),
          child: DataTable(
            horizontalMargin: 12,
            columnSpacing: 18,
            headingRowHeight: 40,
            dataRowMinHeight: 44,
            dataRowMaxHeight: 46,
            headingRowColor: WidgetStateProperty.all(
              const Color(0xFF1E293B),
            ),
            columns: const [
              DataColumn(
                label: Text(
                  'Symbol',
                  style: TextStyle(
                    color: Color(0xFFFFD700),
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                ),
              ),
              DataColumn(
                label: Text(
                  'Expiry',
                  style: TextStyle(
                    color: Color(0xFFFFD700),
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                ),
              ),
              DataColumn(
                label: Text(
                  'Rate',
                  style: TextStyle(
                    color: Color(0xFFFFD700),
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                ),
              ),
              DataColumn(
                label: Text(
                  'Buy',
                  style: TextStyle(
                    color: Color(0xFFFFD700),
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                ),
              ),
              DataColumn(
                label: Text(
                  'Sell',
                  style: TextStyle(
                    color: Color(0xFFFFD700),
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                ),
              ),
              DataColumn(
                label: Text(
                  'High',
                  style: TextStyle(
                    color: Color(0xFFFFD700),
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                ),
              ),
              DataColumn(
                label: Text(
                  'Low',
                  style: TextStyle(
                    color: Color(0xFFFFD700),
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                ),
              ),
              DataColumn(
                label: Text(
                  'Open',
                  style: TextStyle(
                    color: Color(0xFFFFD700),
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                ),
              ),
              DataColumn(
                label: Text(
                  'Close',
                  style: TextStyle(
                    color: Color(0xFFFFD700),
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                ),
              ),
              DataColumn(
                label: Text(
                  'Chg',
                  style: TextStyle(
                    color: Color(0xFFFFD700),
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
            rows: _items.map((item) {
              final isPos = item.chg.startsWith('+');
              final chgColor =
                  isPos ? const Color(0xFF22C55E) : const Color(0xFFEF4444);

              return DataRow(
                color: WidgetStateProperty.resolveWith<Color?>(
                  (states) {
                    if (item.symb.startsWith('Spot')) {
                      return Colors.white.withValues(alpha: 0.02);
                    }
                    return Colors.transparent;
                  },
                ),
                cells: [
                  // Symbol
                  DataCell(
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          item.symb,
                          style: const TextStyle(
                            color: Color(0xFFFFD700),
                            fontWeight: FontWeight.bold,
                            fontSize: 12.5,
                          ),
                        ),
                        if (item.expiry != '-' && !item.isContractActive)
                          Container(
                            margin: const EdgeInsets.only(left: 4),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 4, vertical: 1),
                            decoration: BoxDecoration(
                              color: Colors.redAccent.withValues(alpha: 0.3),
                              borderRadius: BorderRadius.circular(3),
                            ),
                            child: const Text(
                              'Exp',
                              style: TextStyle(
                                color: Colors.redAccent,
                                fontSize: 8,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  // Expiry
                  DataCell(
                    Text(
                      item.expiry,
                      style: TextStyle(
                        color: item.expiry == '-'
                            ? Colors.white38
                            : Colors.white70,
                        fontSize: 12,
                        fontWeight: item.isContractActive
                            ? FontWeight.bold
                            : FontWeight.normal,
                      ),
                    ),
                  ),
                  // Rate / LTP
                  DataCell(
                    Text(
                      item.rate,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 12.5,
                      ),
                    ),
                  ),
                  // Buy
                  DataCell(
                    Text(
                      item.buy,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                      ),
                    ),
                  ),
                  // Sell
                  DataCell(
                    Text(
                      item.sell,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                      ),
                    ),
                  ),
                  // High
                  DataCell(
                    Text(
                      item.high,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                      ),
                    ),
                  ),
                  // Low
                  DataCell(
                    Text(
                      item.low,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                      ),
                    ),
                  ),
                  // Open
                  DataCell(
                    Text(
                      item.open,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                      ),
                    ),
                  ),
                  // Close
                  DataCell(
                    Text(
                      item.close,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                      ),
                    ),
                  ),
                  // Chg
                  DataCell(
                    Text(
                      item.chg,
                      style: TextStyle(
                        color: chgColor,
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
              );
            }).toList(),
          ),
        ),
      ),
    );
  }
}

import 'dart:convert';
import 'dart:math';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:share_plus/share_plus.dart';
import '../../constant/app_info.dart' as app_info;

class ServiceBookingPage extends StatefulWidget {
  const ServiceBookingPage({super.key});

  @override
  State<ServiceBookingPage> createState() => _ServiceBookingPageState();
}

class _ServiceBookingPageState extends State<ServiceBookingPage>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  // Form Controllers
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _phoneController = TextEditingController();
  final TextEditingController _weightController = TextEditingController();
  final TextEditingController _notesController = TextEditingController();

  String _selectedService = 'Gold Tunch Testing';
  DateTime _selectedDate = DateTime.now();
  String _selectedTimeSlot = '10:00 AM - 12:00 PM';
  bool _isLoading = false;

  List<Map<String, dynamic>> _myBookings = [];

  final List<Map<String, dynamic>> _services = [
    {
      'title': 'Gold Tunch Testing',
      'hindi': 'गोल्ड टंच शुद्धता जांच',
      'icon': Icons.science_rounded,
      'duration': '15-20 Mins',
      'desc': 'Computerized computerized XRF & melting touch test',
    },
    {
      'title': 'Laser Soldering',
      'hindi': 'लेज़र सोल्डरिंग व टांका',
      'icon': Icons.bolt_rounded,
      'duration': '30-45 Mins',
      'desc': 'Precision micro laser repair for gold & silver jewellery',
    },
    {
      'title': 'Silver Purity Test',
      'hindi': 'चांदी शुद्धता जांच',
      'icon': Icons.circle_outlined,
      'duration': '15-20 Mins',
      'desc': 'Complete silver bullion & ornament assaying',
    },
    {
      'title': 'Bullion Consultation',
      'hindi': 'बुलियन परामर्श व डिलीवरी',
      'icon': Icons.account_balance_wallet_rounded,
      'duration': '20-30 Mins',
      'desc': 'Direct bullion booking, delivery & assay consultation',
    },
  ];

  final List<String> _timeSlots = [
    '10:00 AM - 12:00 PM',
    '12:00 PM - 02:00 PM',
    '02:30 PM - 05:00 PM',
    '05:00 PM - 07:30 PM',
  ];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _loadUserData();
    _loadBookings();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _nameController.dispose();
    _phoneController.dispose();
    _weightController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _loadUserData() async {
    SharedPreferences sp = await SharedPreferences.getInstance();
    setState(() {
      _nameController.text = sp.getString('name') ?? '';
      _phoneController.text = sp.getString('mobile') ?? '';
    });
  }

  Future<void> _loadBookings() async {
    SharedPreferences sp = await SharedPreferences.getInstance();
    String? jsonStr = sp.getString('service_bookings_list');
    if (jsonStr != null && jsonStr.isNotEmpty) {
      try {
        List<dynamic> list = jsonDecode(jsonStr);
        setState(() {
          _myBookings = list.map((e) => Map<String, dynamic>.from(e)).toList();
        });
      } catch (_) {}
    }
  }

  Future<void> _saveBooking(Map<String, dynamic> booking) async {
    _myBookings.insert(0, booking);
    SharedPreferences sp = await SharedPreferences.getInstance();
    await sp.setString('service_bookings_list', jsonEncode(_myBookings));

    // Also persist in Firestore collection if possible
    try {
      await FirebaseFirestore.instance
          .collection('service_bookings')
          .doc(booking['token'])
          .set(booking);
    } catch (_) {}
  }

  void _confirmBooking() async {
    String name = _nameController.text.trim();
    String phone = _phoneController.text.trim();

    if (name.isEmpty) {
      Get.snackbar('Required', 'Please enter your name',
          backgroundColor: Colors.redAccent, colorText: Colors.white);
      return;
    }
    if (phone.isEmpty || phone.length < 10) {
      Get.snackbar('Required', 'Please enter a valid 10-digit mobile number',
          backgroundColor: Colors.redAccent, colorText: Colors.white);
      return;
    }

    setState(() => _isLoading = true);

    // Generate unique token number
    String token = 'SBT-${1000 + Random().nextInt(9000)}';
    String formattedDate = DateFormat('dd MMM yyyy').format(_selectedDate);

    Map<String, dynamic> newBooking = {
      'token': token,
      'service': _selectedService,
      'name': name,
      'phone': phone,
      'date': formattedDate,
      'timeSlot': _selectedTimeSlot,
      'weight': _weightController.text.trim().isEmpty
          ? 'N/A'
          : '${_weightController.text.trim()} g',
      'notes': _notesController.text.trim(),
      'status': 'Confirmed',
      'bookedAt': DateTime.now().toIso8601String(),
    };

    await _saveBooking(newBooking);

    setState(() {
      _isLoading = false;
      _weightController.clear();
      _notesController.clear();
    });

    _showBookingSuccessDialog(newBooking);
  }

  void _showBookingSuccessDialog(Map<String, dynamic> booking) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        contentPadding: const EdgeInsets.all(24),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.green.shade50,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.check_circle_rounded,
                color: Colors.green,
                size: 54,
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'SLOT CONFIRMED!',
              style: TextStyle(
                fontWeight: FontWeight.w900,
                fontSize: 20,
                color: Colors.black87,
                letterSpacing: 1,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Your service token has been generated successfully.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
            ),
            const SizedBox(height: 18),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFFF8F9FD),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: app_info.goldColor, width: 1.5),
              ),
              child: Column(
                children: [
                  Text(
                    'TOKEN NUMBER',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: Colors.grey.shade600,
                      letterSpacing: 1.5,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    booking['token'],
                    style: TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w900,
                      color: app_info.primaryDarkColor,
                      letterSpacing: 2,
                    ),
                  ),
                  const Divider(height: 20),
                  _buildPassRow('Service', booking['service']),
                  _buildPassRow('Date', booking['date']),
                  _buildPassRow('Time', booking['timeSlot']),
                  _buildPassRow('Weight', booking['weight']),
                ],
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () {
                      _shareSlip(booking);
                    },
                    icon: const Icon(Icons.share_rounded, size: 18),
                    label: const Text('Share Pass'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: app_info.primaryColor,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () {
                      Navigator.pop(ctx);
                      _tabController.animateTo(1); // switch to My Bookings
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: app_info.primaryColor,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: const Text(
                      'View All',
                      style: TextStyle(
                          color: Colors.white, fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPassRow(String title, String val) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(title,
              style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
          Text(val,
              style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: Colors.black87)),
        ],
      ),
    );
  }

  void _shareSlip(Map<String, dynamic> booking) {
    String text = '''
🎫 SHREE BALAJI TUNCH - SERVICE TOKEN
----------------------------------------
Token ID: ${booking['token']}
Service: ${booking['service']}
Client: ${booking['name']}
Phone: ${booking['phone']}
Date: ${booking['date']}
Slot: ${booking['timeSlot']}
Est. Weight: ${booking['weight']}
Status: Confirmed
----------------------------------------
Location: CK 61/57 B1 Kashipura, Varanasi
Please present this token upon arrival.
''';
    try {
      Share.share(text);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF6F8FC),
      appBar: AppBar(
        title: const Text(
          'Service & Slot Booking',
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w700,
            fontSize: 20,
            letterSpacing: 0.5,
          ),
        ),
        backgroundColor: app_info.primaryColor,
        elevation: 0,
        centerTitle: true,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(50),
          child: Container(
            color: app_info.primaryDarkColor,
            child: TabBar(
              controller: _tabController,
              indicatorColor: app_info.goldColor,
              indicatorWeight: 3.5,
              labelColor: app_info.goldColor,
              unselectedLabelColor: Colors.white70,
              labelStyle:
                  const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
              tabs: const [
                Tab(
                  icon: Icon(Icons.add_task_rounded, size: 18),
                  text: 'Book Slot',
                ),
                Tab(
                  icon: Icon(Icons.confirmation_number_rounded, size: 18),
                  text: 'My Tokens',
                ),
              ],
            ),
          ),
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildBookingTab(),
          _buildMyBookingsTab(),
        ],
      ),
    );
  }

  // ==========================================
  // TAB 1: BOOKING FORM
  // ==========================================
  Widget _buildBookingTab() {
    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Banner
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [app_info.primaryColor, app_info.primaryLightColor],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                  color: app_info.primaryColor.withOpacity(0.3),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.15),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(Icons.event_available_rounded,
                      color: app_info.goldColor, size: 28),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Instant Token & Slot Booking',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'Reserve your priority slot for Gold Tunch testing or Laser soldering to avoid counter wait.',
                        style: TextStyle(
                          color: Colors.white.withOpacity(0.85),
                          fontSize: 12,
                          height: 1.3,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 20),

          // Select Service Section
          Text(
            'SELECT REQUIRED SERVICE',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: Colors.grey.shade700,
              letterSpacing: 1,
            ),
          ),
          const SizedBox(height: 10),

          Column(
            children: _services.map((svc) {
              bool isSelected = _selectedService == svc['title'];
              return GestureDetector(
                onTap: () {
                  setState(() => _selectedService = svc['title']);
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? app_info.primaryColor.withOpacity(0.06)
                        : Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: isSelected
                          ? app_info.primaryColor
                          : Colors.grey.shade200,
                      width: isSelected ? 2 : 1,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.03),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? app_info.primaryColor
                              : Colors.grey.shade100,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          svc['icon'],
                          color: isSelected ? Colors.white : Colors.grey.shade700,
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              svc['title'],
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 15,
                                color: isSelected
                                    ? app_info.primaryDarkColor
                                    : Colors.black87,
                              ),
                            ),
                            Text(
                              svc['desc'],
                              style: TextStyle(
                                fontSize: 11.5,
                                color: Colors.grey.shade600,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.grey.shade100,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          svc['duration'],
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: Colors.grey.shade700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),

          const SizedBox(height: 16),

          // Date & Time Slot
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.04),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'BOOKING DATE',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: Colors.grey.shade700,
                        letterSpacing: 1,
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () async {
                        DateTime? picked = await showDatePicker(
                          context: context,
                          initialDate: _selectedDate,
                          firstDate: DateTime.now(),
                          lastDate: DateTime.now().add(const Duration(days: 30)),
                        );
                        if (picked != null) {
                          setState(() => _selectedDate = picked);
                        }
                      },
                      icon: const Icon(Icons.calendar_month_rounded, size: 16),
                      label: Text(
                        DateFormat('dd MMM yyyy').format(_selectedDate),
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
                const Divider(),
                const SizedBox(height: 8),
                Text(
                  'SELECT TIME SLOT',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: Colors.grey.shade700,
                    letterSpacing: 1,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: _timeSlots.map((slot) {
                    bool isSlotSelected = _selectedTimeSlot == slot;
                    return ChoiceChip(
                      label: Text(slot),
                      selected: isSlotSelected,
                      selectedColor: app_info.primaryColor,
                      backgroundColor: const Color(0xFFF6F8FC),
                      labelStyle: TextStyle(
                        color: isSlotSelected ? Colors.white : Colors.black87,
                        fontWeight: isSlotSelected
                            ? FontWeight.bold
                            : FontWeight.w500,
                        fontSize: 12,
                      ),
                      onSelected: (val) {
                        if (val) setState(() => _selectedTimeSlot = slot);
                      },
                    );
                  }).toList(),
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          // Client Details Card
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.04),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'CLIENT & ITEM DETAILS',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: Colors.grey.shade700,
                    letterSpacing: 1,
                  ),
                ),
                const SizedBox(height: 12),
                _buildInputField(
                  label: 'Full Name',
                  hint: 'Enter your name',
                  controller: _nameController,
                  icon: Icons.person_outline_rounded,
                ),
                const SizedBox(height: 12),
                _buildInputField(
                  label: 'Contact Mobile Number',
                  hint: '10-digit mobile number',
                  controller: _phoneController,
                  icon: Icons.phone_android_rounded,
                  keyboardType: TextInputType.phone,
                ),
                const SizedBox(height: 12),
                _buildInputField(
                  label: 'Approximate Weight (Optional in Grams)',
                  hint: 'e.g. 12.500',
                  controller: _weightController,
                  icon: Icons.scale_rounded,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                ),
                const SizedBox(height: 12),
                _buildInputField(
                  label: 'Special Note / Item Type (Optional)',
                  hint: 'e.g. 2 Gold Bangles for touch testing',
                  controller: _notesController,
                  icon: Icons.notes_rounded,
                ),
              ],
            ),
          ),

          const SizedBox(height: 24),

          // Submit Button
          ElevatedButton(
            onPressed: _isLoading ? null : _confirmBooking,
            style: ElevatedButton.styleFrom(
              backgroundColor: app_info.amberColor,
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              elevation: 4,
            ),
            child: _isLoading
                ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Text(
                    'CONFIRM SLOT & GENERATE TOKEN',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1,
                    ),
                  ),
          ),

          const SizedBox(height: 30),
        ],
      ),
    );
  }

  // ==========================================
  // TAB 2: MY TOKENS / BOOKINGS
  // ==========================================
  Widget _buildMyBookingsTab() {
    if (_myBookings.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.confirmation_number_outlined,
                  size: 64, color: Colors.grey.shade400),
              const SizedBox(height: 16),
              const Text(
                'No Booked Slots Found',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Colors.black87,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'You have not booked any service slot yet. Switch to "Book Slot" tab to schedule your appointment.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
              ),
              const SizedBox(height: 20),
              ElevatedButton(
                onPressed: () => _tabController.animateTo(0),
                style: ElevatedButton.styleFrom(
                  backgroundColor: app_info.primaryColor,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                child: const Text('Book A Slot Now',
                    style: TextStyle(color: Colors.white)),
              ),
            ],
          ),
        ),
      );
    }

    return ListView.builder(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.all(16),
      itemCount: _myBookings.length,
      itemBuilder: (context, index) {
        var b = _myBookings[index];
        return Container(
          margin: const EdgeInsets.only(bottom: 14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.grey.shade200),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.04),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Column(
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  color: app_info.primaryDarkColor,
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(16),
                    topRight: Radius.circular(16),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.confirmation_num_rounded,
                            color: Colors.amber, size: 18),
                        const SizedBox(width: 8),
                        Text(
                          b['token'] ?? '',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                            letterSpacing: 1,
                          ),
                        ),
                      ],
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: Colors.green.withOpacity(0.2),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: Colors.green, width: 0.8),
                      ),
                      child: const Text(
                        'CONFIRMED',
                        style: TextStyle(
                          color: Colors.greenAccent,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    _buildPassRow('Service', b['service'] ?? ''),
                    _buildPassRow('Scheduled Date', b['date'] ?? ''),
                    _buildPassRow('Time Slot', b['timeSlot'] ?? ''),
                    _buildPassRow('Client Name', b['name'] ?? ''),
                    _buildPassRow('Weight', b['weight'] ?? ''),
                    const Divider(height: 20),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        TextButton.icon(
                          onPressed: () => _shareSlip(b),
                          icon: const Icon(Icons.share_rounded, size: 16),
                          label: const Text('Share Token'),
                          style: TextButton.styleFrom(
                              foregroundColor: app_info.primaryColor),
                        ),
                        TextButton(
                          onPressed: () {
                            setState(() {
                              _myBookings.removeAt(index);
                            });
                            SharedPreferences.getInstance().then((sp) {
                              sp.setString('service_bookings_list',
                                  jsonEncode(_myBookings));
                            });
                            Get.snackbar('Cancelled', 'Token removed',
                                backgroundColor: Colors.redAccent,
                                colorText: Colors.white);
                          },
                          child: const Text('Cancel Booking',
                              style: TextStyle(color: Colors.redAccent)),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildInputField({
    required String label,
    required String hint,
    required TextEditingController controller,
    required IconData icon,
    TextInputType keyboardType = TextInputType.text,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: Colors.grey.shade700,
          ),
        ),
        const SizedBox(height: 6),
        TextField(
          controller: controller,
          keyboardType: keyboardType,
          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: TextStyle(color: Colors.grey.shade400, fontSize: 13),
            prefixIcon: Icon(icon, color: app_info.primaryColor, size: 18),
            filled: true,
            fillColor: const Color(0xFFF9FAFC),
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide(color: Colors.grey.shade300),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide(color: Colors.grey.shade300),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide(color: app_info.primaryColor, width: 2),
            ),
          ),
        ),
      ],
    );
  }
}

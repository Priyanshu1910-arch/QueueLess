import 'package:flutter/material.dart';
import 'package:frontend_queueless/models/booking_summary.dart';
import 'package:frontend_queueless/models/available_slot.dart';
import 'package:frontend_queueless/services/customer_directory_api_service.dart';

class BookingPage extends StatefulWidget {
  const BookingPage({super.key});
  @override
  State<BookingPage> createState() => BookingPageState();
}

class BookingPageState extends State<BookingPage> with SingleTickerProviderStateMixin {
  static const Color primary = Color(0xFF6C4CF1);
  final CustomerDirectoryApiService api = CustomerDirectoryApiService();
  late final TabController tabs = TabController(length: 3, vsync: this);
  List<BookingSummary> bookings = [];
  bool loading = true;
  String? error;

  @override
  void initState() { super.initState(); load(); }
  @override
  void dispose() { tabs.dispose(); api.close(); super.dispose(); }
  void refreshPage() => load();

  Future<void> load() async {
    setState(() { loading = true; error = null; });
    try {
      final result = await api.myBookings();
      if (mounted) setState(() { bookings = result; loading = false; });
    } catch (e) {
      if (mounted) setState(() { error = e.toString().replaceFirst('Exception: ', ''); loading = false; });
    }
  }

  List<BookingSummary> getTabBookings(int index) => bookings.where((booking) {
        if (index == 0) return booking.status == 'CONFIRMED' || booking.status == 'CHECKED_IN';
        if (index == 1) return booking.status == 'COMPLETED' || booking.status == 'NO_SHOW';
        return booking.status == 'CANCELLED';
      }).toList();

  Future<void> cancel(BookingSummary booking) async {
    final confirmed = await showDialog<bool>(context: context, builder: (dialogContext) => AlertDialog(
      title: const Text('Cancel appointment?'),
      content: const Text('This will release your reserved time slot.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Keep booking')),
        FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Cancel appointment')),
      ],
    ));
    if (confirmed != true) return;
    try {
      await api.cancelBooking(booking.id);
      await load();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Appointment cancelled.')));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))));
    }
  }

  Future<void> reschedule(BookingSummary booking) async {
    final now = DateTime.now();
    final date = await showDatePicker(context: context, initialDate: DateUtils.dateOnly(now), firstDate: DateUtils.dateOnly(now), lastDate: DateUtils.dateOnly(now.add(const Duration(days: 90))));
    if (date == null || !mounted) return;
    try {
      final slots = await api.slots(booking.businessId, booking.offeringId, date);
      if (!mounted) return;
      if (slots.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No times are available that day.')));
        return;
      }
      final slot = await showModalBottomSheet<AvailableSlot>(context: context, builder: (sheetContext) => SafeArea(child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.all(16),
        children: [const Text('Choose a new time', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)), const SizedBox(height: 10), ...slots.map((value) => ListTile(
          leading: const Icon(Icons.schedule, color: primary),
          title: Text(TimeOfDay.fromDateTime(value.startAt.toLocal()).format(sheetContext)),
          onTap: () => Navigator.pop(sheetContext, value),
        ))],
      )));
      if (slot == null) return;
      await api.rescheduleBooking(booking.id, slot.id);
      await load();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Appointment rescheduled.')));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))));
    }
  }

  Future<void> review(BookingSummary booking) async {
    var rating = 5;
    final comment = TextEditingController();
    final result = await showDialog<bool>(context: context, builder: (dialogContext) => StatefulBuilder(builder: (context, setDialogState) => AlertDialog(
      title: const Text('Rate your visit'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        Row(mainAxisAlignment: MainAxisAlignment.center, children: List.generate(5, (index) => IconButton(onPressed: () => setDialogState(() => rating = index + 1), icon: Icon(index < rating ? Icons.star : Icons.star_border, color: const Color(0xFFF4B400), size: 32)))),
        TextField(controller: comment, maxLength: 1200, maxLines: 4, decoration: const InputDecoration(labelText: 'Share a comment (optional)', border: OutlineInputBorder())),
      ]),
      actions: [TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')), FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Submit review'))],
    )));
    if (result != true) { comment.dispose(); return; }
    try {
      await api.reviewBooking(booking.id, rating: rating, comment: comment.text.trim());
      await load();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Thanks for sharing your review.')));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))));
    } finally { comment.dispose(); }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: const Color(0xFFF8F7FC),
        appBar: AppBar(
          title: const Text('My bookings'),
          backgroundColor: const Color(0xFFF8F7FC),
          bottom: TabBar(controller: tabs, labelColor: primary, indicatorColor: primary, tabs: const [
            Tab(text: 'Upcoming'), Tab(text: 'Completed'), Tab(text: 'Cancelled'),
          ]),
          actions: [IconButton(onPressed: load, icon: const Icon(Icons.refresh))],
        ),
        body: loading
            ? const Center(child: CircularProgressIndicator())
            : error != null
                ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Column(mainAxisSize: MainAxisSize.min, children: [Text(error!, textAlign: TextAlign.center), TextButton(onPressed: load, child: const Text('Try again'))])))
                : TabBarView(controller: tabs, children: List.generate(3, (index) => _bookingList(index))),
      );

  Widget _bookingList(int tabIndex) {
    final entries = getTabBookings(tabIndex);
    if (entries.isEmpty) return ListView(children: [const SizedBox(height: 140), Icon(tabIndex == 0 ? Icons.event_available_outlined : Icons.history, size: 52, color: Colors.grey), const SizedBox(height: 12), Center(child: Text(tabIndex == 0 ? 'No upcoming appointments' : 'No bookings in this section'))]);
    return RefreshIndicator(
      onRefresh: load,
      child: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: entries.length,
        separatorBuilder: (context, index) => const SizedBox(height: 12),
        itemBuilder: (context, index) {
          final booking = entries[index];
          final localStart = booking.startAt.toLocal();
          final canCancel = tabIndex == 0 && booking.status == 'CONFIRMED' && localStart.isAfter(DateTime.now());
          return Card(child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [const Icon(Icons.storefront_outlined, color: primary), const SizedBox(width: 10), Expanded(child: Text(booking.businessName, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16))), _status(booking.status)]),
              const SizedBox(height: 14),
              Text(booking.offeringName, style: const TextStyle(fontSize: 15)),
              Text('Price at booking: ₹${booking.priceAtBooking.toStringAsFixed(2)}', style: const TextStyle(color: Colors.black54)),
              const SizedBox(height: 6),
              Text('${localStart.day}/${localStart.month}/${localStart.year} · ${TimeOfDay.fromDateTime(localStart).format(context)}', style: const TextStyle(color: Colors.black54)),
              if (canCancel) ...[
                const SizedBox(height: 10),
                Wrap(alignment: WrapAlignment.end, spacing: 8, children: [
                  TextButton(onPressed: () => reschedule(booking), child: const Text('Reschedule')),
                  TextButton(onPressed: () => cancel(booking), child: const Text('Cancel appointment')),
                ]),
              ],
              if (booking.status == 'COMPLETED') ...[
                const SizedBox(height: 8),
                Align(alignment: Alignment.centerRight, child: booking.reviewed
                    ? const Chip(avatar: Icon(Icons.check, size: 16), label: Text('Reviewed'))
                    : TextButton.icon(onPressed: () => review(booking), icon: const Icon(Icons.star_outline), label: const Text('Rate your visit'))),
              ],
            ]),
          ));
        },
      ),
    );
  }

  Widget _status(String status) {
    final color = status == 'COMPLETED' ? Colors.green : status == 'CANCELLED' || status == 'NO_SHOW' ? Colors.grey : primary;
    return Container(padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5), decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(20)), child: Text(status.replaceAll('_', ' '), style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w600)));
  }
}

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:frontend_queueless/config/api_config.dart';
import 'package:frontend_queueless/models/business_listing.dart';
import 'package:frontend_queueless/models/category_item.dart';
import 'package:frontend_queueless/screens/customer/business_details_page.dart';
import 'package:frontend_queueless/services/customer_directory_api_service.dart';

class ExplorePage extends StatefulWidget {
  const ExplorePage({super.key, this.initialQuery = '', this.initialCategoryId});
  final String initialQuery;
  final int? initialCategoryId;

  @override
  State<ExplorePage> createState() => ExplorePageState();
}

class ExplorePageState extends State<ExplorePage> {
  static const Color primary = Color(0xFF6C4CF1);
  final CustomerDirectoryApiService api = CustomerDirectoryApiService();
  final TextEditingController searchController = TextEditingController();
  Timer? searchDelay;
  List<CategoryItem> categories = [];
  List<BusinessListing> businesses = [];
  int? selectedCategoryId;
  bool loading = true;
  String? error;
  String sortBy = 'Name A-Z';

  List<BusinessListing> get sortedBusinesses {
    final values = List<BusinessListing>.of(businesses);
    switch (sortBy) {
      case 'Name Z-A':
        values.sort((a, b) => b.name.toLowerCase().compareTo(a.name.toLowerCase()));
      case 'Category':
        values.sort((a, b) => a.categoryName.toLowerCase().compareTo(b.categoryName.toLowerCase()));
      default:
        values.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    }
    return values;
  }

  @override
  void initState() {
    super.initState();
    searchController.text = widget.initialQuery;
    selectedCategoryId = widget.initialCategoryId;
    load();
  }

  @override
  void dispose() {
    searchDelay?.cancel();
    searchController.dispose();
    api.close();
    super.dispose();
  }

  void refreshPage() => load();

  Future<void> load() async {
    setState(() { loading = true; error = null; });
    try {
      final results = await Future.wait([
        api.categories(),
        api.businesses(search: searchController.text, categoryId: selectedCategoryId),
      ]);
      if (!mounted) return;
      setState(() {
        categories = results[0] as List<CategoryItem>;
        businesses = results[1] as List<BusinessListing>;
        loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() { loading = false; error = e.toString().replaceFirst('Exception: ', ''); });
    }
  }

  void searchChanged(String value) {
    searchDelay?.cancel();
    searchDelay = Timer(const Duration(milliseconds: 350), load);
  }

  IconData _categoryIcon(CategoryItem category) {
    if (category.iconCodePoint == null) return Icons.category_outlined;
    return IconData(category.iconCodePoint!, fontFamily: category.iconFontFamily);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: const Color(0xFFF8F7FC),
        appBar: AppBar(
          title: const Text('Explore businesses'),
          backgroundColor: const Color(0xFFF8F7FC),
          actions: [PopupMenuButton<String>(
            tooltip: 'Sort businesses',
            icon: const Icon(Icons.sort),
            initialValue: sortBy,
            onSelected: (value) => setState(() => sortBy = value),
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'Name A-Z', child: Text('Name A-Z')),
              PopupMenuItem(value: 'Name Z-A', child: Text('Name Z-A')),
              PopupMenuItem(value: 'Category', child: Text('Category')),
            ],
          )],
        ),
        body: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: TextField(
              controller: searchController,
              onChanged: searchChanged,
              decoration: InputDecoration(
                hintText: 'Search businesses or services',
                prefixIcon: const Icon(Icons.search, color: primary),
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
              ),
            ),
          ),
          SizedBox(
            height: 52,
            child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 14), children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: ChoiceChip(label: const Text('All'), selected: selectedCategoryId == null, onSelected: (_) {
                  setState(() => selectedCategoryId = null); load();
                }),
              ),
              ...categories.map((category) => Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: ChoiceChip(
                      avatar: Icon(_categoryIcon(category), size: 17, color: primary),
                      label: Text(category.name),
                      selected: selectedCategoryId == category.id,
                      onSelected: (_) {
                        setState(() => selectedCategoryId = category.id);
                        load();
                      },
                    ),
                  )),
            ]),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: RefreshIndicator(
              onRefresh: load,
              child: loading
                  ? const Center(child: CircularProgressIndicator())
                  : error != null
                      ? ListView(children: [const SizedBox(height: 120), Center(child: Text(error!, textAlign: TextAlign.center)), Center(child: TextButton(onPressed: load, child: const Text('Try again')))])
                      : businesses.isEmpty
                          ? ListView(children: [const SizedBox(height: 120), const Icon(Icons.storefront_outlined, size: 48, color: Colors.grey), const Center(child: Padding(padding: EdgeInsets.all(16), child: Text('No approved businesses match your search.')))])
                          : ListView.separated(
                              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                              itemCount: sortedBusinesses.length,
                              separatorBuilder: (context, index) => const SizedBox(height: 12),
                              itemBuilder: (context, index) => _businessCard(sortedBusinesses[index]),
                            ),
            ),
          ),
        ]),
      );

  Widget _businessCard(BusinessListing business) => Card(
        color: Colors.white,
        child: ListTile(
          contentPadding: const EdgeInsets.all(14),
          leading: CircleAvatar(
            backgroundColor: const Color(0xFFECE7FF),
            backgroundImage: business.logoUrl == null ? null : NetworkImage('${ApiConfig.baseUrl}${business.logoUrl}'),
            child: business.logoUrl == null ? const Icon(Icons.storefront_outlined, color: primary) : null,
          ),
          title: Text(business.name, style: const TextStyle(fontWeight: FontWeight.bold)),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 5),
            child: Text('${business.categoryName}\n${business.address}', maxLines: 2, overflow: TextOverflow.ellipsis),
          ),
          isThreeLine: true,
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => BusinessDetailsPage(business: business))),
        ),
      );
}

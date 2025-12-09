import 'dart:async';
import 'package:flutter/material.dart';
import 'package:store_manager/models/product.dart';
import 'package:store_manager/servises/google_drive_servise.dart';
import 'package:store_manager/servises/local_db_service.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:store_manager/models/category.dart';

class AppProducts extends StatefulWidget {
  const AppProducts({super.key});

  @override
  State<AppProducts> createState() => _AppProductsState();
}

class _AppProductsState extends State<AppProducts> {
  final GoogleDriveService _driveService = GoogleDriveService.instance;
  final LocalDbService _localDbService = LocalDbService.instance;
  List<Product> _products = [];
  List<Category> _categories = [];
  bool _isFirstLoad = true;
  bool _isSyncing = false;
  StreamSubscription<List<ConnectivityResult>>? _connectivitySubscription;

  @override
  void initState() {
    super.initState();
    _init();
    _connectivitySubscription = Connectivity().onConnectivityChanged.listen(_updateConnectionStatus);
  }

  @override
  void dispose() {
    _connectivitySubscription?.cancel();
    super.dispose();
  }

  Future<void> _init() async {
    await _loadDataFromLocalDb();
    if (_driveService.isSignedIn()) {
      _safeSyncWithGoogleDrive();
    }
    if (mounted) {
      setState(() {
        _isFirstLoad = false;
      });
    }
  }

  Future<void> _loadDataFromLocalDb() async {
    final cachedProducts = await _localDbService.getCachedProducts();
    final cachedCategories = await _localDbService.getCachedCategories();
    if (mounted) {
      setState(() {
        _products = cachedProducts;
        _categories = cachedCategories;
      });
    }
  }

  Future<void> _safeSyncWithGoogleDrive() async {
    final connectivityResult = await Connectivity().checkConnectivity();
    if (connectivityResult.contains(ConnectivityResult.none) || !_driveService.isSignedIn() || _isSyncing) {
      return;
    }

    if (mounted) {
      setState(() {
        _isSyncing = true;
      });
    }

    try {
      final localProducts = await _localDbService.getCachedProducts();
      List<Product> remoteProducts = [];
      try {
        final driveProductsRaw = await _driveService.getProducts();
        remoteProducts = driveProductsRaw.map((p) => Product.fromJson(p)).toList();
      } catch (e) {
        print('Failed to load remote products: $e');
      }

      final mergedMap = <String, Product>{};
      for (var p in localProducts) { mergedMap[p.id] = p; }
      for (var p in remoteProducts) { 
        if (!mergedMap.containsKey(p.id)) {
          mergedMap[p.id] = p;
        } else {
          mergedMap[p.id] = p;
        }
      }
      final mergedProducts = mergedMap.values.toList();

      if (mounted) {
        setState(() {
          _products = mergedProducts;
        });
      }

      await _localDbService.cacheProducts(mergedProducts);
      if (mergedProducts.isNotEmpty) {
        unawaited(_driveService.saveProducts(mergedProducts.map((p) => p.toJson()).toList()));
      }

    } catch (e) {
      if (!_isFirstLoad && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error syncing products: $e')));
      }
    } finally {
      if (mounted) {
        setState(() {
          _isSyncing = false;
        });
      }
    }
  }

  Future<void> _updateAndSync(Product updatedProduct) async {
    setState(() {
      final index = _products.indexWhere((p) => p.id == updatedProduct.id);
      if (index >= 0) {
        _products[index] = updatedProduct;
      } else {
        _products.add(updatedProduct);
      }
    });
    await _localDbService.cacheProducts(_products);
    _syncChangesToCloud();
  }

  Future<void> _syncChangesToCloud() async {
    if (!_driveService.isSignedIn()) return;
    try {
      await _driveService.saveProducts(_products.map((p) => p.toJson()).toList());
    } catch (e) {
      print('Failed to sync products to cloud: $e');
    }
  }

  void _updateConnectionStatus(List<ConnectivityResult> result) {
    if (!result.contains(ConnectivityResult.none) && _driveService.isSignedIn()) {
      _safeSyncWithGoogleDrive();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Manage Products'),
        actions: [
          IconButton(
            icon: const Icon(Icons.sync),
            onPressed: _safeSyncWithGoogleDrive,
            tooltip: 'Sync with Google Drive',
          )
        ],
      ),
      body: Column(
        children: [
          if (_isSyncing) const LinearProgressIndicator(),
          if (_isFirstLoad)
            const Expanded(child: Center(child: CircularProgressIndicator()))
          else if (_products.isEmpty)
            const Expanded(child: Center(child: Text('No products found. Tap + to add one.')))
          else
            Expanded(
              child: RefreshIndicator(
                onRefresh: _safeSyncWithGoogleDrive,
                child: ListView.builder(
                  itemCount: _products.length,
                  itemBuilder: (context, index) {
                    final product = _products[index];
                    return Card(
                      margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      child: ListTile(
                        leading: const Icon(Icons.shopping_bag_outlined),
                        title: Text(product.name),
                        subtitle: Text('Category: ${product.category} | Price: \$${product.price.toStringAsFixed(2)} | Stock: ${product.stock}'),
                        trailing: IconButton(
                          icon: const Icon(Icons.delete, color: Colors.red),
                          onPressed: () => _deleteProduct(product.id),
                        ),
                        onTap: () => _showProductDialog(product: product),
                      ),
                    );
                  },
                ),
              ),
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _showProductDialog(),
        child: const Icon(Icons.add),
      ),
    );
  }

  void _showProductDialog({Product? product}) {
    final isEditing = product != null;
    final nameController = TextEditingController(text: isEditing ? product.name : '');
    final priceController = TextEditingController(text: isEditing ? product.price.toString() : '');
    final stockController = TextEditingController(text: isEditing ? product.stock.toString() : '');
    final skuController = TextEditingController(text: isEditing ? product.sku : '');
    String? selectedCategory = isEditing ? product.category : null;

    if (selectedCategory != null && !_categories.any((c) => c.name == selectedCategory)) {
      selectedCategory = null;
    }

    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text(isEditing ? 'Edit Product' : 'Add Product'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(controller: nameController, decoration: const InputDecoration(labelText: 'Name', border: OutlineInputBorder()), autofocus: true),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  value: selectedCategory,
                  hint: const Text('Select Category'),
                  items: _categories.map((Category category) {
                    return DropdownMenuItem<String>(
                      value: category.name,
                      child: Text(category.name),
                    );
                  }).toList(),
                  onChanged: (newValue) {
                    selectedCategory = newValue;
                  },
                  decoration: const InputDecoration(border: OutlineInputBorder()),
                ),
                const SizedBox(height: 16),
                TextField(controller: priceController, decoration: const InputDecoration(labelText: 'Price', border: OutlineInputBorder()), keyboardType: const TextInputType.numberWithOptions(decimal: true)),
                const SizedBox(height: 16),
                TextField(controller: stockController, decoration: const InputDecoration(labelText: 'Stock', border: OutlineInputBorder()), keyboardType: TextInputType.number),
                const SizedBox(height: 16),
                TextField(controller: skuController, decoration: const InputDecoration(labelText: 'SKU (optional)', border: OutlineInputBorder())),
              ],
            ),
          ),
          actions: [
            TextButton(child: const Text('Cancel'), onPressed: () => Navigator.of(context).pop()),
            ElevatedButton(
              child: const Text('Save'),
              onPressed: () async {
                final newProduct = Product(
                  id: isEditing ? product.id : DateTime.now().millisecondsSinceEpoch.toString(),
                  name: nameController.text.trim(),
                  category: selectedCategory ?? '',
                  price: double.tryParse(priceController.text) ?? 0.0,
                  stock: int.tryParse(stockController.text) ?? 0,
                  sku: skuController.text.trim(),
                );

                await _updateAndSync(newProduct);
                if (mounted) Navigator.of(context).pop();
              },
            ),
          ],
        );
      },
    );
  }

  Future<void> _deleteProduct(String id) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Product'),
        content: const Text('Are you sure you want to delete this product?'),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.of(context).pop(true), child: const Text('Delete', style: TextStyle(color: Colors.red))),
        ],
      ),
    );

    if (confirmed != true) return;

    setState(() {
      _products.removeWhere((p) => p.id == id);
    });
    await _localDbService.cacheProducts(_products);
    _syncChangesToCloud();

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Product deleted'), backgroundColor: Colors.red));
    }
  }
}

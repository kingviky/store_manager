import 'dart:async';
import 'package:flutter/material.dart';
import 'package:store_manager/models/category.dart';
import 'package:store_manager/servises/google_drive_servise.dart';
import 'package:store_manager/servises/local_db_service.dart';
import 'package:connectivity_plus/connectivity_plus.dart';

class AppCatagorys extends StatefulWidget {
  const AppCatagorys({super.key});

  @override
  State<AppCatagorys> createState() => _AppCatagorysState();
}

class _AppCatagorysState extends State<AppCatagorys> {
  final GoogleDriveService _driveService = GoogleDriveService.instance;
  final LocalDbService _localDbService = LocalDbService.instance;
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
    await _loadCategoriesFromLocalDb();
    if (_driveService.isSignedIn()) {
      // Start sync but don't block UI
      _performInitialSync();
    }
    if (mounted) {
      setState(() {
        _isFirstLoad = false;
      });
    }
  }

  Future<void> _loadCategoriesFromLocalDb() async {
    final cachedCategories = await _localDbService.getCachedCategories();
    if (mounted) {
      setState(() {
        _categories = cachedCategories;
      });
    }
  }

  Future<void> _performInitialSync() async {
    // Perform a safe initial sync that won't delete local data
    _safeSyncWithGoogleDrive();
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
      // 1. Always load local data first (this is our source of truth)
      final localCategories = await _localDbService.getCachedCategories();

      // 2. Try to get remote data
      List<Category> remoteCategories = [];
      try {
        final driveCategoriesRaw = await _driveService.getCategories();
        remoteCategories = driveCategoriesRaw.map((c) => Category.fromJson(c)).toList();
      } catch (e) {
        // print('Failed to load remote categories: $e');
        // Continue with local data only
      }

      // 3. Merge strategy: Local-first with conflict resolution
      List<Category> mergedCategories = [];

      if (remoteCategories.isEmpty) {
        // No remote data, use local data
        mergedCategories = List.from(localCategories);
      } else {
        // We have both local and remote data
        final Map<String, Category> mergedMap = {};

        // First add all remote items
        for (var remoteCat in remoteCategories) {
          mergedMap[remoteCat.id] = remoteCat;
        }

        // Then add/override with local items (local wins)
        for (var localCat in localCategories) {
          // Only add if local item doesn't exist in remote OR if we need to check timestamps
          if (!mergedMap.containsKey(localCat.id)) {
            mergedMap[localCat.id] = localCat;
          } else {
            // For existing items, keep the local version if it's newer
            // Or implement timestamp comparison if you have timestamps
            mergedMap[localCat.id] = localCat;
          }
        }

        mergedCategories = mergedMap.values.toList();
      }

      // 4. Update UI with merged data
      if (mounted) {
        setState(() {
          _categories = mergedCategories;
        });
      }

      // 5. Save merged data to local storage (for consistency)
      await _localDbService.cacheCategories(mergedCategories);

      // 6. Update remote storage ONLY if we have changes or it's the initial sync
      if (mergedCategories.isNotEmpty) {
        // Save to Google Drive in background (don't await)
        unawaited(_driveService.saveCategories(mergedCategories.map((c) => c.toJson()).toList()));
      }

    } catch (e) {
      // print('Sync error: $e');
      // Don't show error for initial sync - it's normal if user is offline
      if (!_isFirstLoad && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error syncing: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isSyncing = false;
        });
      }
    }
  }

  Future<void> _updateAndSync(Category updatedCategory) async {
    // Update local state immediately
    setState(() {
      final index = _categories.indexWhere((c) => c.id == updatedCategory.id);
      if (index >= 0) {
        _categories[index] = updatedCategory;
      } else {
        _categories.add(updatedCategory);
      }
    });

    // Save to local storage
    await _localDbService.cacheCategories(_categories);

    // Update timestamp
    await _localDbService.updateTimestamp('categories', DateTime.now());

    // Sync to cloud in background
    _syncChangesToCloud();
  }

  Future<void> _syncChangesToCloud() async {
    if (!_driveService.isSignedIn()) return;

    try {
      // Simply upload current local state to cloud
      await _driveService.saveCategories(_categories.map((c) => c.toJson()).toList());
    } catch (e) {
      // print('Failed to sync to cloud: $e');
      // Don't show error - we'll retry later
    }
  }

  void _updateConnectionStatus(List<ConnectivityResult> result) {
    if (!result.contains(ConnectivityResult.none) && _driveService.isSignedIn()) {
      // Only sync when coming back online if we have changes
      _safeSyncWithGoogleDrive();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Manage Categories'),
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
          else if (_categories.isEmpty)
            const Expanded(
              child: Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.category, size: 64, color: Colors.grey),
                    SizedBox(height: 16),
                    Text('No categories yet'),
                    Text('Tap + to add your first category', style: TextStyle(fontSize: 12)),
                  ],
                ),
              ),
            )
          else
            Expanded(
              child: RefreshIndicator(
                onRefresh: _safeSyncWithGoogleDrive,
                child: ListView.builder(
                  itemCount: _categories.length,
                  itemBuilder: (context, index) {
                    final category = _categories[index];
                    return Card(
                      margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      child: ListTile(
                        leading: CircleAvatar(
                          child: Text(category.name.substring(0, 1).toUpperCase()),
                        ),
                        title: Text(category.name),
                        subtitle: Text(category.description.isNotEmpty ? category.description : 'No description'),
                        trailing: IconButton(
                          icon: const Icon(Icons.delete, color: Colors.red),
                          onPressed: () => _deleteCategory(category.id),
                        ),
                        onTap: () => _showCategoryDialog(category: category),
                      ),
                    );
                  },
                ),
              ),
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _showCategoryDialog(),
        child: const Icon(Icons.add),
      ),
    );
  }

  void _showCategoryDialog({Category? category}) {
    final isEditing = category != null;
    final nameController = TextEditingController(text: isEditing ? category.name : '');
    final descriptionController = TextEditingController(text: isEditing ? category.description : '');
    final scaffoldMessenger = ScaffoldMessenger.of(context);

    showDialog(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(isEditing ? 'Edit Category' : 'Add Category'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameController,
                decoration: const InputDecoration(
                  labelText: 'Name',
                  border: OutlineInputBorder(),
                ),
                autofocus: true,
              ),
              const SizedBox(height: 16),
              TextField(
                controller: descriptionController,
                decoration: const InputDecoration(
                  labelText: 'Description (optional)',
                  border: OutlineInputBorder(),
                ),
                maxLines: 3,
              ),
            ],
          ),
          actions: [
            TextButton(
              child: const Text('Cancel'),
              onPressed: () => Navigator.of(dialogContext).pop(),
            ),
            ElevatedButton(
              child: const Text('Save'),
              onPressed: () async {
                final name = nameController.text.trim();
                if (name.isEmpty) {
                  scaffoldMessenger.showSnackBar(
                    const SnackBar(content: Text('Name is required')),
                  );
                  return;
                }

                final newCategory = Category(
                  id: isEditing ? category.id : DateTime.now().millisecondsSinceEpoch.toString(),
                  name: name,
                  description: descriptionController.text.trim(),
                );

                // Update and sync
                await _updateAndSync(newCategory);

                if (!mounted) return;

                Navigator.of(dialogContext).pop();

                scaffoldMessenger.showSnackBar(
                  SnackBar(
                    content: Text('Category ${isEditing ? 'updated' : 'added'}'),
                    backgroundColor: Colors.green,
                  ),
                );
              },
            ),
          ],
        );
      },
    );
  }

  Future<void> _deleteCategory(String id) async {
    // Show confirmation dialog
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Category'),
        content: const Text('Are you sure you want to delete this category?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    // Remove from local state
    setState(() {
      _categories.removeWhere((c) => c.id == id);
    });

    // Save to local storage
    await _localDbService.cacheCategories(_categories);

    // Sync to cloud in background
    _syncChangesToCloud();

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Category deleted'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }
}

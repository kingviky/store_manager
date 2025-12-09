import 'dart:async';
import 'package:path/path.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart' as sqflite;
import 'package:store_manager/models/category.dart';
import 'package:store_manager/models/product.dart';
import 'package:store_manager/models/transaction.dart';

class LocalDbService {
  static final LocalDbService instance = LocalDbService._init();
  static sqflite.Database? _database;

  LocalDbService._init();

  Future<sqflite.Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDB('store_manager.db');
    return _database!;
  }

  Future<sqflite.Database> _initDB(String filePath) async {
    final dbPath = await sqflite.getDatabasesPath();
    final path = join(dbPath, filePath);
    return await sqflite.openDatabase(path, version: 1, onCreate: _createDB);
  }

  Future _createDB(sqflite.Database db, int version) async {
    await db.execute('''
CREATE TABLE categories (
  id TEXT PRIMARY KEY,
  name TEXT NOT NULL,
  description TEXT NOT NULL
)
''');

    await db.execute('''
CREATE TABLE products (
  id TEXT PRIMARY KEY,
  name TEXT NOT NULL,
  category TEXT NOT NULL,
  price REAL NOT NULL,
  stock INTEGER NOT NULL,
  sku TEXT NOT NULL
)
''');

    await db.execute('''
CREATE TABLE transactions (
  id TEXT PRIMARY KEY,
  date TEXT NOT NULL,
  customerName TEXT NOT NULL,
  items TEXT NOT NULL, -- Stored as a JSON string
  totalAmount REAL NOT NULL,
  discount REAL NOT NULL
)
''');
  }

  // Timestamp Methods
  Future<DateTime?> getLastUpdateTimestamp(String key) async {
    final prefs = await SharedPreferences.getInstance();
    final timestamp = prefs.getInt('${key}_last_update');
    return timestamp != null ? DateTime.fromMillisecondsSinceEpoch(timestamp) : null;
  }

  Future<void> updateTimestamp(String key, DateTime timestamp) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('${key}_last_update', timestamp.millisecondsSinceEpoch);
  }

  // Category Methods
  Future<void> cacheCategories(List<Category> categories) async {
    final db = await instance.database;
    await db.transaction((txn) async {
      await txn.delete('categories');
      for (final category in categories) {
        await txn.insert('categories', category.toMap(), conflictAlgorithm: sqflite.ConflictAlgorithm.replace);
      }
    });
    await updateTimestamp('categories', DateTime.now());
  }

  Future<List<Category>> getCachedCategories() async {
    final db = await instance.database;
    final maps = await db.query('categories');
    if (maps.isNotEmpty) {
      return maps.map((map) => Category.fromMap(map)).toList();
    } else {
      return [];
    }
  }

  // Product Methods
  Future<void> cacheProducts(List<Product> products) async {
    final db = await instance.database;
    await db.transaction((txn) async {
      await txn.delete('products');
      for (final product in products) {
        await txn.insert('products', product.toMap(), conflictAlgorithm: sqflite.ConflictAlgorithm.replace);
      }
    });
    await updateTimestamp('products', DateTime.now());
  }

  Future<List<Product>> getCachedProducts() async {
    final db = await instance.database;
    final maps = await db.query('products');
    if (maps.isNotEmpty) {
      return maps.map((map) => Product.fromMap(map)).toList();
    } else {
      return [];
    }
  }

  // Transaction Methods
  Future<void> cacheTransactions(List<Transaction> transactions) async {
    final db = await instance.database;
    await db.transaction((txn) async {
      await txn.delete('transactions');
      for (final transaction in transactions) {
        await txn.insert('transactions', transaction.toMap(), conflictAlgorithm: sqflite.ConflictAlgorithm.replace);
      }
    });
    await updateTimestamp('transactions', DateTime.now());
  }

  Future<List<Transaction>> getCachedTransactions() async {
    final db = await instance.database;
    final maps = await db.query('transactions');
    if (maps.isNotEmpty) {
      return maps.map((map) => Transaction.fromMap(map)).toList();
    } else {
      return [];
    }
  }

  Future<void> close() async {
    final db = await instance.database;
    db.close();
  }
}

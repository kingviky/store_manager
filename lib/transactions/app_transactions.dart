import 'dart:async';
import 'package:flutter/material.dart';
import 'package:store_manager/models/transaction.dart';
import 'package:store_manager/servises/google_drive_servise.dart';
import 'package:store_manager/servises/local_db_service.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:intl/intl.dart';
import 'package:store_manager/transactions/transaction_detail_screen.dart';

class AppTransactions extends StatefulWidget {
  const AppTransactions({super.key});

  @override
  State<AppTransactions> createState() => _AppTransactionsState();
}

class _AppTransactionsState extends State<AppTransactions> {
  final GoogleDriveService _driveService = GoogleDriveService.instance;
  final LocalDbService _localDbService = LocalDbService.instance;
  List<Transaction> _transactions = [];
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
    await _loadTransactionsFromLocalDb();
    if (_driveService.isSignedIn()) {
      _safeSyncWithGoogleDrive();
    }
    if (mounted) {
      setState(() {
        _isFirstLoad = false;
      });
    }
  }

  Future<void> _loadTransactionsFromLocalDb() async {
    final cachedTransactions = await _localDbService.getCachedTransactions();
    if (mounted) {
      setState(() {
        _transactions = cachedTransactions;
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
      final localTransactions = await _localDbService.getCachedTransactions();
      List<Transaction> remoteTransactions = [];
      try {
        final driveTransactionsRaw = await _driveService.getTransactions();
        remoteTransactions = driveTransactionsRaw.map((t) => Transaction.fromJson(t)).toList();
      } catch (e) {
        print('Failed to load remote transactions: $e');
      }

      final mergedMap = <String, Transaction>{};
      for (var t in localTransactions) { mergedMap[t.id] = t; }
      for (var t in remoteTransactions) {
        if (!mergedMap.containsKey(t.id)) {
          mergedMap[t.id] = t;
        } else {
          mergedMap[t.id] = t;
        }
      }
      final mergedTransactions = mergedMap.values.toList();

      if (mounted) {
        setState(() {
          _transactions = mergedTransactions;
        });
      }

      await _localDbService.cacheTransactions(mergedTransactions);
      if (mergedTransactions.isNotEmpty) {
        unawaited(_driveService.saveTransactions(mergedTransactions.map((t) => t.toJson()).toList()));
      }

    } catch (e) {
      if (!_isFirstLoad && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error syncing transactions: $e')));
      }
    } finally {
      if (mounted) {
        setState(() {
          _isSyncing = false;
        });
      }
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
        title: const Text('Transaction History'),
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
          else if (_transactions.isEmpty)
            const Expanded(child: Center(child: Text('No transactions found.')))
          else
            Expanded(
              child: RefreshIndicator(
                onRefresh: _safeSyncWithGoogleDrive,
                child: ListView.builder(
                  itemCount: _transactions.length,
                  itemBuilder: (context, index) {
                    final transaction = _transactions[index];
                    return Card(
                      margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      child: ListTile(
                        leading: const Icon(Icons.receipt_long),
                        title: Text('Customer: ${transaction.customerName}'),
                        subtitle: Text('Date: ${DateFormat.yMd().add_jms().format(transaction.date)} | Total: \$${transaction.totalAmount.toStringAsFixed(2)}'),
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) => TransactionDetailScreen(transaction: transaction),
                            ),
                          );
                        },
                      ),
                    );
                  },
                ),
              ),
            ),
        ],
      ),
    );
  }
}

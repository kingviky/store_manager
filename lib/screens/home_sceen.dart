import 'dart:async';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:store_manager/catagorys/app_catagorys.dart';
import 'package:store_manager/products/app_products.dart';
import 'package:store_manager/servises/google_drive_servise.dart';
import 'package:store_manager/transactions/app_transactions.dart';

class Home extends StatefulWidget {
  const Home({super.key});

  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  final GoogleDriveService _driveService = GoogleDriveService.instance;
  bool _isRightSidebarVisible = true;
  StreamSubscription<List<ConnectivityResult>>? _connectivitySubscription;
  List<ConnectivityResult> _connectivityResult = [ConnectivityResult.none];

  @override
  void initState() {
    super.initState();
    _driveService.signInSilently().then((_) => setState(() {}));
    _initConnectivity();
    _connectivitySubscription = Connectivity().onConnectivityChanged.listen(_updateConnectionStatus);
  }

  @override
  void dispose() {
    _connectivitySubscription?.cancel();
    super.dispose();
  }

  Future<void> _initConnectivity() async {
    final result = await Connectivity().checkConnectivity();
    _updateConnectionStatus(result);
  }

  void _updateConnectionStatus(List<ConnectivityResult> result) {
    setState(() {
      _connectivityResult = result;
    });
  }

  void _signIn() async {
    final success = await _driveService.signInInteractively();
    if (success) {
      setState(() {});
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Sign-In Successful!')),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Google Sign-In failed or was cancelled.')),
      );
    }
  }

  void _signOut() async {
    await _driveService.signOut();
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF1E1F25),
      body: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth > 800) {
            return _buildWideLayout(context);
          } else {
            return _buildNarrowLayout(context);
          }
        },
      ),
    );
  }

  Widget _buildCloudStatusIcon() {
    final bool isOnline = !_connectivityResult.contains(ConnectivityResult.none);
    final bool isSignedIn = _driveService.isSignedIn();

    IconData icon;
    Color color;
    String tooltip;

    if (isSignedIn && isOnline) {
      icon = Icons.cloud_done;
      color = Colors.green;
      tooltip = 'Online & Synced to Google Drive';
    } else if (isSignedIn && !isOnline) {
      icon = Icons.cloud_off;
      color = Colors.amber;
      tooltip = 'Offline - Data is saved locally';
    } else {
      icon = Icons.cloud_off;
      color = Colors.grey;
      tooltip = 'Not signed in - Data is saved locally';
    }

    return IconButton(
      icon: Icon(icon, color: color),
      tooltip: tooltip,
      onPressed: () {
        showDialog(
            context: context,
            builder: (context) => AlertDialog(
                  title: const Text('Sync Status'),
                  content: Text(tooltip),
                  actions: [
                    TextButton(
                      child: const Text('OK'),
                      onPressed: () => Navigator.of(context).pop(),
                    )
                  ],
                ));
      },
    );
  }

  Widget _buildWideLayout(BuildContext context) {
    return Row(
      children: [
        _buildNavRail(context, isDrawer: false),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Task Management',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 24),
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildTaskColumn('DRAFT', [
                        _buildTaskCard('Main Task', const Color(0xFF8E55E9)),
                        _buildTaskCard('Secondary Task', const Color(0xFFE9558E)),
                      ]),
                      const SizedBox(width: 16),
                      _buildTaskColumn('IN PROGRESS', [
                        _buildTaskCard('Main Task', const Color(0xFFE9558E), progress: 0.75),
                        _buildTaskCard('Secondary Task', const Color(0xFF55E98E)),
                      ]),
                      const SizedBox(width: 16),
                      _buildTaskColumn('EDITING', [
                        _buildTaskCard('Main Task', const Color(0xFF55C1E9)),
                        _buildTaskCard('Secondary Task', const Color(0xFFE9A355)),
                        _buildTaskCard('Tertiary Task', const Color(0xFFE95555)),
                      ]),
                      const SizedBox(width: 16),
                      _buildTaskColumn('DONE', [
                        _buildTaskCard('Main Task', const Color(0xFF8E55E9)),
                        _buildTaskCard('Secondary Task', const Color(0xFFE9558E)),
                      ]),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        if (_isRightSidebarVisible) _buildRightSidebar(),
      ],
    );
  }

  Widget _buildNarrowLayout(BuildContext context) {
    return DefaultTabController(
      length: 4,
      child: Scaffold(
        backgroundColor: const Color(0xFF1E1F25),
        appBar: AppBar(
          backgroundColor: const Color(0xFF2A2D3E),
          title: const Text('Task Management'),
          actions: [_buildCloudStatusIcon()],
          bottom: const TabBar(
            tabs: [
              Tab(text: 'DRAFT'),
              Tab(text: 'IN PROGRESS'),
              Tab(text: 'EDITING'),
              Tab(text: 'DONE'),
            ],
          ),
        ),
        drawer: Drawer(
          child: _buildNavRail(context, isDrawer: true),
        ),
        body: TabBarView(
          children: [
            ListView(children: [_buildTaskCard('Main Task', const Color(0xFF8E55E9)), _buildTaskCard('Secondary Task', const Color(0xFFE9558E))]),
            ListView(children: [_buildTaskCard('Main Task', const Color(0xFFE9558E), progress: 0.75), _buildTaskCard('Secondary Task', const Color(0xFF55E98E))]),
            ListView(children: [_buildTaskCard('Main Task', const Color(0xFF55C1E9)), _buildTaskCard('Secondary Task', const Color(0xFFE9A355)), _buildTaskCard('Tertiary Task', const Color(0xFFE95555))]),
            ListView(children: [_buildTaskCard('Main Task', const Color(0xFF8E55E9)), _buildTaskCard('Secondary Task', const Color(0xFFE9558E))]),
          ],
        ),
      ),
    );
  }

  Widget _buildNavRail(BuildContext context, {required bool isDrawer}) {
    return Container(
      width: isDrawer ? null : 80,
      color: const Color(0xFF2A2D3E),
      child: Column(
        children: [
          const SizedBox(height: 40),
          if (isDrawer)
            IconButton(
              icon: const Icon(Icons.close, color: Colors.white),
              tooltip: 'Close',
              onPressed: () => Navigator.of(context).pop(),
            )
          else
            IconButton(
              icon: const Icon(Icons.menu, color: Colors.white),
              tooltip: 'Toggle Sidebar',
              onPressed: () {
                setState(() {
                  _isRightSidebarVisible = !_isRightSidebarVisible;
                });
              },
            ),
          const SizedBox(height: 40),
          IconButton(
            icon: const Icon(Icons.grid_view, color: Colors.white),
            tooltip: 'Products',
            onPressed: () {
              if (isDrawer) Navigator.of(context).pop();
              Navigator.push(context, MaterialPageRoute(builder: (context) => const AppProducts()));
            },
          ),
          const SizedBox(height: 20),
          IconButton(
              icon: const Icon(Icons.email_outlined, color: Colors.white),
              tooltip: 'Transactions',
              onPressed: () {
                if (isDrawer) Navigator.of(context).pop();
                Navigator.push(context, MaterialPageRoute(builder: (context) => const AppTransactions()));
              }),
          const SizedBox(height: 20),
          IconButton(onPressed: () {}, icon: const Icon(Icons.check_circle_outline, color: Colors.white), tooltip: 'Tasks'),
          const SizedBox(height: 20),
          IconButton(
            icon: const Icon(Icons.calendar_today_outlined, color: Colors.white),
            tooltip: 'Categories',
            onPressed: () {
              if (isDrawer) Navigator.of(context).pop();
              Navigator.push(context, MaterialPageRoute(builder: (context) => const AppCatagorys()));
            },
          ),
          const Spacer(),
          if (isDrawer) _buildUserInfo(),
        ],
      ),
    );
  }

  Widget _buildRightSidebar() {
    return Container(
      width: 300,
      padding: const EdgeInsets.all(16.0),
      color: const Color(0xFF2A2D3E),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 20),
          _buildUserInfo(),
          const SizedBox(height: 30),
          const Text('COMPLETED TASKS', style: TextStyle(color: Colors.white54)),
          const SizedBox(height: 10),
          const SizedBox(height: 50), // Placeholder for chart
          const Text('EFFICIENCY', style: TextStyle(color: Colors.white54)),
          const SizedBox(height: 10),
          const SizedBox(height: 50), // Placeholder for chart
          const Text('PLAN', style: TextStyle(color: Colors.white54)),
          const SizedBox(height: 10), // Placeholder for list
        ],
      ),
    );
  }

  Widget _buildUserInfo() {
    final user = _driveService.getCurrentUser();
    if (user != null) {
      return Padding(
        padding: const EdgeInsets.all(8.0),
        child: Column(
          children: [
            Row(
              children: [
                _buildCloudStatusIcon(),
                const Spacer(),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(user.displayName ?? '', style: const TextStyle(color: Colors.white, fontSize: 18)),
                    Text(user.email, style: const TextStyle(color: Colors.white70, fontSize: 12)),
                  ],
                ),
                const SizedBox(width: 10),
                user.photoUrl != null
                    ? CircleAvatar(backgroundImage: NetworkImage(user.photoUrl!))
                    : const CircleAvatar(child: Icon(Icons.person)),
              ],
            ),
            const SizedBox(height: 10),
            ElevatedButton.icon(
              icon: const Icon(Icons.logout),
              label: const Text('Sign Out'),
              onPressed: _signOut,
            ),
          ],
        ),
      );
    } else {
      return Padding(
        padding: const EdgeInsets.all(8.0),
        child: Column(
          children: [
            _buildCloudStatusIcon(),
            const SizedBox(height: 10),
            ElevatedButton.icon(
              icon: const Icon(Icons.login),
              label: const Text('Sign In with Google'),
              onPressed: _signIn,
            ),
          ],
        ),
      );
    }
  }

  Widget _buildTaskColumn(String title, List<Widget> tasks) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(color: Colors.white54, fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 16),
          Expanded(child: ListView(children: tasks)),
        ],
      ),
    );
  }

  Widget _buildTaskCard(String title, Color color, {double? progress}) {
    return Card(
      color: const Color(0xFF2A2D3E),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8.0)),
      margin: const EdgeInsets.all(8.0),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Row(
              children: [
                Container(
                  width: 20,
                  height: 20,
                  decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                ),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Lorem ipsum dolor sit amet',
                    style: TextStyle(color: Colors.white70, fontSize: 12),
                    overflow: TextOverflow.ellipsis,
                    maxLines: 2,
                  ),
                ),
              ],
            ),
            if (progress != null) ...[
              const SizedBox(height: 8),
              LinearProgressIndicator(
                value: progress,
                backgroundColor: Colors.grey[700],
                valueColor: AlwaysStoppedAnimation<Color>(color),
              ),
              const SizedBox(height: 4),
              Align(
                alignment: Alignment.centerRight,
                child: Text('${(progress * 100).toInt()}%', style: const TextStyle(color: Colors.white70, fontSize: 12)),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

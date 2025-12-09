import 'package:flutter/material.dart';
import 'package:store_manager/screens/home_sceen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MaterialApp(home: Home(), debugShowCheckedModeBanner: false));
}

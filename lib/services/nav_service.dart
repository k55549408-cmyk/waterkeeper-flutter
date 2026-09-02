import 'package:flutter/material.dart';

class NavService {
  static final key = GlobalKey<NavigatorState>();
  static BuildContext? get context => key.currentContext;
}

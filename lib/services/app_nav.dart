import 'package:flutter/widgets.dart';

/// Lets services open screens (e.g. the built-in player from the dock).
final appNavigator = GlobalKey<NavigatorState>();

/// Screens that act like apps: "builtin:music", "builtin:radio".
final builtinApps = <String, (String label, String icon, WidgetBuilder)>{};

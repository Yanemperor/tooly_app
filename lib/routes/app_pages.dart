import 'package:flutter/material.dart';
import 'package:get/get.dart';

abstract final class AppPages {
  static const root = '/';
  static final pages = <GetPage>[
    GetPage(
      name: root,
      page: () => const Scaffold(body: Center(child: Text('工具狸'))),
    ),
  ];
}

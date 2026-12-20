import '../app/modules/suiyong/home.dart';
import 'package:get/get.dart';

abstract final class AppPages {
  static const root = '/';
  static final pages = <GetPage>[
    GetPage(
      name: root,
      page: () => const Home(),
      binding: BindingsBuilder(() {
        Get.put(ShelfController());
      }),
    ),
  ];
}

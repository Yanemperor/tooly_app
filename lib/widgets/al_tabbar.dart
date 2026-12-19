import 'package:flutter/material.dart';

import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:tooly_app/widgets/al_tab_indicator.dart';

import '../common/app_colors.dart';

// 枚举
enum AlTabAlignmentType { start, evenly }

class AlTabBar extends StatelessWidget {
  final ValueChanged<int> onTabSwitch;
  final TabController tabController;
  final List<String> tabTitles;
  final AlTabAlignmentType alignmentType;

  const AlTabBar({
    super.key,
    required this.onTabSwitch,
    required this.tabController,
    required this.tabTitles,
    this.alignmentType = AlTabAlignmentType.start,
  });

  @override
  Widget build(BuildContext context) {
    final scrollable = alignmentType == AlTabAlignmentType.start;
    return TabBar(
      onTap: onTabSwitch,
      controller: tabController,
      isScrollable: scrollable,
      tabAlignment: scrollable ? TabAlignment.start : TabAlignment.fill,
      tabs: tabTitles.map((e) => Tab(text: e, height: 24.h)).toList(),
      labelColor: AppColors.title,
      unselectedLabelColor: AppColors.text,
      labelStyle: TextStyle(fontSize: 16.sp, fontWeight: FontWeight.bold),
      unselectedLabelStyle: TextStyle(
        fontSize: 14.sp,
        fontWeight: FontWeight.normal,
      ),
      dividerColor: Colors.transparent,
      indicator: AlTabIndicator(
        width: 16.w,
        height: 3.h,
        radius: 13.r,
        bottomPadding: 0.h,
        color: AppColors.primary,
      ),
    );
  }
}

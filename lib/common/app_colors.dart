import 'package:flutter/material.dart';

/// 使用方法：
/// 设置颜色:AppColors.primary
/// 设置透明度:AppColors.bg.opacity(0.5)
/// 全局颜色规范
class AppColors {
  // -----------------------------
  // 基础色
  // -----------------------------
  static const Color bg = Color(0xFFF7F8FF); // 页面背景色
  static const Color navTitle = Color(0xFF000000); // 导航栏标题颜色
  static const Color title = Color(0xFF333333); // 标题
  static const Color text = Color(0xFF666666); // 普通文本
  static const Color hint = Color(0xFF999999); // 提示文字 / 占位文字
  static const Color line = Color(0xFFE0E6EE); // 分割线
  static const Color disabled = Color(0xFFCCCCCC); // 不可用状态 置灰
  static const Color hintBg = Color(0xFFF5F7FB); // 提示文字,占位文字背景颜色
  static const Color selectedColor = Color(0xFFDDF9F3); // 筛选项选中颜色

  // -----------------------------
  // 主题色 / 品牌色
  // -----------------------------
  static const Color primary = Color(0xFF36B39B); // 主色

  // -----------------------------
  // 功能色
  // -----------------------------
  static const Color price = Color(0xFFFF5700); // 主要⽤于金额、提示、⻆标和需要突出氛围的场景
  static const Color success = Color(0xFF2BCA54); // 成功 / 对勾
  static const Color warning = Color(0xFFFFB800); // 警告 / 注意
  static const Color error = Color(0xFFFF0000); // 错误 / 报错

  // -----------------------------
  // 状态 / 交互色
  // -----------------------------
  static const Color link = Color(0xFF36B39B); // 链接 / 可点击文字
  static const Color selected = Color(0xFFE6F7FF); // 选中背景
  static const Color overlay = Color(0x33000000); // 半透明遮罩
  static const Color shadow = Color(0x1A000000); // 阴影
  static const Color stateBg = Color(0xFFEAFAEE); // 状态角标背景
  static const Color boxShadow = Color(0xFFECEEF9); // 卡片阴影
  static const Color blue = Color(0xFF0084FF); // 蓝色
  static const Color white = Color(0xFFFFFFFF); // 白色

  // -----------------------------
  // 渐变色示例
  // -----------------------------
  static const LinearGradient primaryGradient = LinearGradient(
    colors: [Color(0xFF46CF93), Color(0xFF36B39B)],
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
  );
}

extension ColorExtension on Color {
  /// 设置透明度，opacity 范围 0.0~1.0
  Color opacity(double opacity) {
    return withValues(
      alpha: opacity, // 直接使用 0.0~1.0 的 double
      red: null,
      green: null,
      blue: null,
    );
  }
}

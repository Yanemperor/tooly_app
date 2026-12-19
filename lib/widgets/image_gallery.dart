import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

class ImageGallery extends StatefulWidget {
  final List<String> imageUrls;
  final int initialIndex;
  const ImageGallery({
    super.key,
    required this.imageUrls,
    this.initialIndex = 0,
  });

  @override
  State<ImageGallery> createState() => _ImageGalleryState();
}

class _ImageGalleryState extends State<ImageGallery> {
  late final PageController _pageController;
  late int _currentIndex;

  @override
  void initState() {
    super.initState();
    _currentIndex =
        widget.imageUrls.isEmpty
            ? 0
            : widget.initialIndex.clamp(0, widget.imageUrls.length - 1);
    _pageController = PageController(initialPage: _currentIndex);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: Image.asset(
            'assets/images/close_icon.png',
            width: 32.w,
            height: 32.h,
          ),
          onPressed: () => Navigator.pop(context),
        ),
        backgroundColor: Colors.black,
        elevation: 0,
        systemOverlayStyle: SystemUiOverlayStyle.light,
      ),
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          PageView.builder(
            controller: _pageController,
            itemCount: widget.imageUrls.length,
            onPageChanged: (index) => setState(() => _currentIndex = index),
            itemBuilder: (context, index) {
              return GestureDetector(
                onTap: () => Navigator.pop(context), // 点击图片关闭
                child: Center(
                  child: Image.network(
                    widget.imageUrls[index],
                    fit: BoxFit.contain, // 保持图片比例，完整显示
                    errorBuilder: (context, error, stackTrace) {
                      return const Center(child: Text('图片加载失败'));
                    },
                  ),
                ),
              );
            },
            // 可选：添加页面切换动画效果
            pageSnapping: true,
            physics: const BouncingScrollPhysics(), // 弹性滑动效果
          ),

          if (widget.imageUrls.isNotEmpty) _bottomIndicator(),
        ],
      ),
    );
  }

  Widget _bottomIndicator() {
    return Positioned(
      bottom: 36.h, // 距离底部 40 像素（可根据需求调整）
      left: 0,
      right: 0,
      child: Center(
        child: Text(
          '${_currentIndex + 1}/${widget.imageUrls.length}',
          style: TextStyle(color: Colors.white, fontSize: 14.sp),
        ),
      ),
    );
  }
}

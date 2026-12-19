import 'dart:async';
import 'package:flutter/material.dart';

/// 倒计时定时器工具类
class ALCountdownTimer {
  Timer? _timer;
  int _countdownSeconds;
  final int _totalSeconds;
  final ValueChanged<int>? onTick;
  final VoidCallback? onFinish;
  bool _isCountingDown = false;

  /// 获取当前倒计时秒数
  int get currentSeconds => _countdownSeconds;

  /// 获取是否正在倒计时
  bool get isCountingDown => _isCountingDown;

  /// 构造函数
  /// [totalSeconds] 倒计时总秒数
  /// [onTick] 每秒触发的回调，参数为剩余秒数
  /// [onFinish] 倒计时结束时的回调
  ALCountdownTimer({int totalSeconds = 60, this.onTick, this.onFinish})
    : assert(totalSeconds > 0),
      _countdownSeconds = totalSeconds,
      _totalSeconds = totalSeconds;

  /// 开始倒计时
  void start() {
    if (_isCountingDown) return;

    _isCountingDown = true;
    _countdownSeconds = _totalSeconds;
    _tick();
  }

  /// 停止倒计时
  void stop() {
    _timer?.cancel();
    _isCountingDown = false;
  }

  /// 重置倒计时
  void reset() {
    stop();
    _countdownSeconds = _totalSeconds;
    onTick?.call(_countdownSeconds);
  }

  /// 重新开始倒计时
  void restart() {
    stop();
    start();
  }

  /// 定时器计时
  void _tick() {
    _timer?.cancel();

    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_countdownSeconds > 0) {
        _countdownSeconds--;
        onTick?.call(_countdownSeconds);
      }
      if (_countdownSeconds == 0) {
        _isCountingDown = false;
        timer.cancel();
        onFinish?.call();
      }
    });
  }

  /// 释放资源
  void dispose() {
    _timer?.cancel();
    _isCountingDown = false;
  }
}

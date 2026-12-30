# 随用（Suiyong）

基于工具狸 Flutter 工程开发的个人 iOS 工具。默认使用本机数据。双方分别登录后，可在「我的 → 数据共享」开启或接收共享。共享服务独立部署，客户端可通过 `--dart-define=SHARE_API_URL=https://可信域名/app-api/suiyong/` 指定服务地址。原生通道仅接入 iOS。详见[打包、安装与真机验收](IOS.md)。

## 许可证

本项目采用 [PolyForm Noncommercial License 1.0.0](LICENSE)。**未经权利人另行授权，禁止商业使用。**

可按许可条款进行非商业使用、修改和分发。分发时须附上许可全文或许可链接，并保留规定的声明。教育机构、慈善组织等的适用范围以许可证原文为准。第三方依赖、字体及其他第三方资源遵循各自的许可条款。

## 本地开发

本次使用 Flutter 3.29.3 和 Dart 3.7.2 验证。Android 使用 JDK 17，iOS 需要 Xcode、对应的 iOS 平台组件和 CocoaPods。

```sh
flutter pub get
flutter analyze
flutter test
flutter run
```

没有接入 API 时无需环境配置。需要网络时，按构建目标传入服务地址，例如：

```sh
flutter run --dart-define=API_BASE_URL=https://api.example.com
```

## 新增模块

- 在 `lib/app/modules/<模块名>/` 下按需放置页面、控制器、模型及 GetX Binding，在 `lib/routes/app_pages.dart` 注册 GetPage。替换根页面即可更改启动入口。
- `lib/main.dart` 统一提供 ScreenUtil 和 GetMaterialApp。颜色在 `lib/common/app_colors.dart`，通用组件在 `lib/widgets/`。
- 应用名和包标识沿用现有工程。若创建不同应用，发布前同步核对 Android applicationId、iOS Bundle Identifier 和签名团队。

## 网络

`lib/services/api_client.dart` 的 ApiClient 默认读取 API_BASE_URL，也可直接传入 baseUrl。非调试构建只接受 HTTPS。请求路径以 / 开头，禁止传入绝对地址。请求头仅本次有效。下面的路径和响应格式仅作接入示例。

```dart
final client = ApiClient();
try {
  final names = await client.request<List<String>>(
    '/items',
    query: {'page': 1},
    decode: (data) => (data as List).cast<String>().toList(),
  );
  // 使用 names
} finally {
  client.close();
}
```

按服务生命周期复用 client。由 decode 校验业务状态并解析数据，失败时抛出异常。HTTP 错误保留 DioException。调用方可注入 token 读取函数和 onUnauthorized 回调处理当前凭证的 HTTP 401。切换环境时关闭旧 client 并隔离会话。工程不包含具体登录策略、凭证存储和请求日志。

## 分页

`lib/common/base/paged_controller.dart` 的 PagedController 接收异步函数 (page, pageSize) → List，页码从 1 开始。返回数量小于 pageSize 表示末页，失败应抛出异常。由页面创建控制器并调用 refresh()，离开时调用 dispose()。

`lib/widgets/paged_list.dart` 的 PagedList 支持下拉刷新、滚动加载、空列表和重试。刷新覆盖旧请求的结果，失败保留现有内容。可直接参考 `test/widget_test.dart` 的组件用例。

## 发布

Android Release 不再使用调试密钥。需要签名时，在本机创建已忽略的 `android/key.properties`，配置 storeFile（绝对路径或相对 android/ 的路径）、storePassword、keyAlias 和 keyPassword。缺少该文件时 Release 未签名。不要提交密钥或密码。

iOS 在 Xcode 打开 `ios/Runner.xcworkspace` 检查签名。修改插件后运行 `flutter pub get` 和 `cd ios && pod install`。Web 可运行 `flutter build web`。

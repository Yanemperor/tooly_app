# 随用 iOS 开发与安装

使用 Flutter 3.29.3、GetX 和 ScreenUtil。仓库默认应用标识为 `xyz.alonghub.tooly`，真机签名以本机 Runner 的配置为准。Xcode 27.3 要求最低部署版本为 iOS 15，Runner 和 CocoaPods 目标均按此设置。

将 Flutter SDK 放在持久目录（本机为 `~/Developer/flutter`）。移动 SDK 后在项目根目录运行以下命令，重新生成 Xcode 使用的路径和 Pods。请打开工作区而非单独的工程。

```sh
export PATH="$HOME/Developer/flutter/bin:$PATH"
flutter precache --ios
flutter pub get
(cd ios && pod install)
open ios/Runner.xcworkspace
```

## 本地验证

### 仅真机、节省空间

本机已装 iPhoneOS SDK、Flutter 缓存和 Pods。可取消 Xcode 的运行时下载，在项目根目录执行以下命令。

```sh
export PATH="$HOME/Developer/flutter/bin:$PATH"
bash scripts/ios-device.sh
```

该脚本单独构建 Release 真机目标，跳过资源目录和 Main.storyboard 编译，保留 LaunchScreen.storyboard。仅此路径启用 DEVICE_ONLY，用代码创建 Flutter 窗口，使用白底「随用」启动图和独立 PNG 图标。产物 `build/ios-device/Suiyong-unsigned.ipa` 需签名后安装。Xcode 的常规 Run 按钮仍可能提示下载。此路径已验证编译和打包，启动界面和图标仍需在真机确认。

### 常规 Xcode 路径

若已安装与 Xcode 配套的 iOS 平台及运行时，可在项目根目录执行以下命令。

```sh
export PATH="$HOME/Developer/flutter/bin:$PATH"
flutter pub get
flutter analyze
flutter test
TZ=America/Los_Angeles flutter test test/suiyong_test.dart
flutter build ios --release --no-codesign
open ios/Runner.xcworkspace
```

## 个人免费签名

1. 在 Xcode 设置中登录自己的 Apple Account。连接并信任 iPhone，按设备提示打开开发者模式。
2. 选择 Runner 项目和 Runner Target，在 Signing & Capabilities 中选择自己的 Personal Team，使用自动管理签名。核对标识与已有安装一致。若团队无权使用该标识，先排查原团队，避免直接变更标识或卸载。
3. 选择 iPhone，使用 Product → Run 验证。日常使用建议先用 `flutter devices` 查看设备 ID，再运行 `flutter run --release -d 设备ID`。未签名产物无法直接安装。
4. [Apple Personal Team 说明](https://developer.apple.com/help/account/basics/about-your-developer-account/)列出 7 天描述文件期限。设置页可手工记录最近签名日期，按当地第 6 天上午 9 点估算提醒。该日期随本机钥匙串保存，不包含在手动导出的文件中。每次刷新后更新记录。
5. 到期前导出备份，保持团队与标识一致再次安装。核对文案、原图、朋友和通知数量，切勿先卸载。通知受权限、专注模式及系统调度影响。

## 可选的 Mac mini 与 AltStore Classic

先在没有重要数据的环境验证兼容性。用 [AltServer](https://faq.altstore.io/altstore-classic/altserver) 安装 AltStore Classic，让 Mac mini 保持运行且与手机同一 Wi-Fi 或通过 USB 连接。准备供其重签的 IPA 时，在项目根目录运行以下命令。

```sh
set -e
flutter build ios --release --no-codesign
stage="$(mktemp -d)"
mkdir "$stage/Payload"
ditto build/ios/iphoneos/Runner.app "$stage/Payload/Runner.app"
ditto -c -k --keepParent "$stage/Payload" build/ios/Suiyong.ipa
```

导出备份后把 IPA 传到手机，在 AltStore 的 My Apps 中通过加号选择文件。核对重签后的应用标识及数据容器是否沿用，若不同请停止覆盖并保留原安装。开启后台刷新，定期核查剩余时间，必要时用 [Refresh All](https://faq.altstore.io/altstore-classic/your-altstore) 手动刷新。后台刷新没有成功保证。本次没有实际安装或验证续签。

## 数据和权限

- 本机钥匙串自动保存压缩 JSON，包含文案顺序、照片标题和二维码内容、打开方式、朋友资料及最近签名日期，不含图片字节。使用解锁后可访问且仅限本机的钥匙串项目。启动时本地记录优先，缺少索引或旧版空列表时尝试恢复，手动清空后的空列表优先。重建的二维码仅反映保存的文字，未识别或无法编码的照片需补图。系统不保证删除应用后仍可读取钥匙串，删除前请导出完整备份。
- Application Support 保存 JSON 索引和独立照片文件。备份为 .suiyong 文件，包含 8 字节大端清单长度、版本 1 的 UTF-8 JSON 清单和逐张原图。清单上限 64 MiB，照片单独流式读写。恢复先验证记录和图片，再确认覆盖。仅导入可信来源的备份，尤其留意自定义跳转地址。文件未加密。
- iOS 14 起使用 PHPicker 选择单张照片，旧版用系统相册选择器。Info.plist 包含照片读取与添加用途说明。保存到相册时申请添加权限，无相机、通讯录或远程推送。生日及手动签名提醒共用本地通知，按时间保留最近 64 条，每位朋友最多预排两次生日，定期打开应用刷新。
- Flutter 新增 flutter_localizations、flutter_slidable 和 lunar。原生功能使用系统 Photos、PhotosUI、Vision、UserNotifications 及文件和分享面板。

## 共享同步

双方各自登录。未开启个人共享时，个人记录只保存在本机。接收他人共享后，切换空间会同时切换数据目录和提醒。默认只开放记录，所有者可按分类、记录类型和单条内容调整权限。

首次开启共享时批量导入，之后只发送变动的条目。同一次操作涉及多条内容时一起提交。照片只同步解析出的链接和元数据，本机有原图就沿用，没有原图就生成二维码。没有有效链接的个人照片仅留在本机。

完整的 suiyong.json 包含当前空间的记录、设置、读取游标、每项版本和待同步操作。回到前台或在首页定期检查更新，合并完成后原子替换文件。共享页面可以手动刷新。离线保存后请在退出账号或删除应用前确认待同步提示已消失。发生冲突时，可先导出本机备份，再重新载入服务器数据。

## 真机验收清单（均待测）

- [ ] 用两个独立账号验证共享与撤销。断网新增喂奶记录并重启，恢复网络后确认另一台设备只增加一条。双方分别修改不同条目，确认刷新后均保留。再同时修改同一条目，确认不会静默覆盖。

- [ ] 长按拖动文案，在置顶和普通分组内分别排序，编辑并重启后核对顺序、多行文案、置顶、左滑、一次性复制、未保存退出提示。验证闲鱼、微信、支付宝已装与未装时的反馈，以及自定义链接。
- [ ] 导入大图、HEIC、多码、无二维码、纯文本和普通 HTTPS。验证相册拒绝及有限访问、原图删除后可查看、替换后旧链接消失、保存回相册。
- [ ] 分别用微信和支付宝验证真实停车场二维码。支付宝默认方式和菜单均应在支付宝内打开 HTTP(S) 网址，核对多参数链接。微信及非网址内容需手动从相册扫码，不执行二维码中的任意 Scheme。记录设备系统、应用版本、链接类型与结果，避免记录私人链接。动态码失效需重新获取。
- [ ] 测试通知拒绝和重新授权，设置今天几分钟后的生日，检查前后台触发、点击详情、修改和删除、时区切换及超过 64 条的数量。核对续签提醒。
- [ ] 导出到文件，验证取消、损坏文件、覆盖恢复、提醒重建和续签后数据留存。用测试数据验收覆盖操作。

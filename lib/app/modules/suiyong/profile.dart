part of 'home.dart';

class _Profile extends StatefulWidget {
  const _Profile(this.shelf);
  final ShelfController shelf;
  @override
  State<_Profile> createState() => _ProfileState();
}

class _ProfileState extends State<_Profile> {
  RyuAccount get account => widget.shelf.account;
  bool busy = false;
  String? error;

  @override
  void initState() {
    super.initState();
    busy = !account.hasSnapshot;
    _restore();
  }

  Future<void> _restore() async {
    final shelf = widget.shelf;
    final before = (account.email, account.nickname);
    if (error != null) {
      setState(() {
        busy = true;
        error = null;
      });
    }
    final foreground = busy;
    try {
      await account.restore();
      if (shelf.shares.viewer != null &&
          shelf.shares.viewer != account.userId) {
        await shelf.disconnect();
      }
    } catch (e) {
      if (!mounted || account.hasSnapshot) return;
      error = e is AccountError ? e.message : '无法读取本机登录信息';
    }
    if (!mounted || busy != foreground) return;
    if (foreground || before != (account.email, account.nickname)) {
      setState(() => busy = false);
    }
  }

  Future<void> _logout() async {
    setState(() => busy = true);
    try {
      final shelf = widget.shelf;
      await shelf.guard(() async {
        final pending = await shelf.pendingSpaces();
        if (!mounted) return;
        final confirmed =
            pending.isEmpty
                ? await ask('退出龙联账号？', '本机记录会保留。', '退出登录')
                : await ask(
                  '还有未同步的修改',
                  '${pending.join('、')} 有修改尚未上传。退出会清空待同步队列和收到的共享缓存，个人记录保留。建议先取消，切换到对应空间刷新数据。',
                  '放弃同步并退出',
                );
        if (!confirmed || !mounted) return;
        try {
          await shelf.disconnect();
          await account.logout();
          error = null;
        } on AccountError catch (e) {
          toast(e.message);
        }
      }, wait: true);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final signedIn = account.email != null;
    final name = account.nickname;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        _Panel([
          ListTile(
            contentPadding: const EdgeInsets.all(16),
            leading: const CircleAvatar(
              radius: 24,
              child: Icon(Icons.person_outline_rounded),
            ),
            title: Text(
              signedIn
                  ? (name == null || name.isEmpty ? '龙联账号' : name)
                  : '登录龙联账号',
            ),
            subtitle: Text(
              busy ? '请稍候…' : error ?? account.email ?? '使用邮箱验证码登录',
            ),
            trailing:
                busy || signedIn && error == null
                    ? null
                    : Icon(error == null ? Icons.chevron_right : Icons.refresh),
            onTap:
                busy
                    ? null
                    : error != null
                    ? _restore
                    : signedIn
                    ? null
                    : () async {
                      await Get.to(() => _EmailLogin(account));
                      if (mounted) setState(() {});
                    },
          ),
        ]),
        const SizedBox(height: 16),
        _Panel([
          if (signedIn)
            ListTile(
              leading: const Icon(Icons.group_outlined),
              title: const Text('数据共享'),
              subtitle:
                  widget.shelf.guest
                      ? Text('当前数据 · ${widget.shelf.shares.active!.email}')
                      : null,
              trailing: const Icon(Icons.chevron_right),
              onTap: busy ? null : () => Get.to(() => const _SharingPage()),
            ),
          ListTile(
            leading: const Icon(Icons.settings_outlined),
            title: const Text('设置'),
            trailing: const Icon(Icons.chevron_right),
            onTap: widget.shelf._openSettings,
          ),
          if (signedIn || error != null)
            ListTile(
              leading: const Icon(Icons.logout_rounded),
              title: const Text('退出登录'),
              onTap: busy ? null : _logout,
            ),
        ]),
      ],
    );
  }
}

class _EmailLogin extends StatefulWidget {
  const _EmailLogin(this.account);
  final RyuAccount account;
  @override
  State<_EmailLogin> createState() => _EmailLoginState();
}

class _EmailLoginState extends State<_EmailLogin> {
  RyuAccount get account => widget.account;
  late final email = TextEditingController(text: account.sentTo);
  final code = TextEditingController();
  late bool sent = account.sentTo != null;
  bool busy = false;
  String? error;
  Timer? timer;
  int get seconds =>
      ((account.resendAt?.difference(DateTime.now()).inMilliseconds ?? 0) /
              1000)
          .ceil();

  @override
  void initState() {
    super.initState();
    _countdown();
  }

  void _countdown() {
    timer?.cancel();
    if (seconds <= 0) return;
    timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (seconds <= 0) t.cancel();
      setState(() {});
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    email.dispose();
    code.dispose();
    super.dispose();
  }

  Future<void> _submit({bool resend = false}) async {
    if (busy) return;
    final address = email.text.trim().toLowerCase();
    final verify = sent && !resend;
    if (!verify && seconds > 0) return;
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(address)) {
      setState(() => error = '请输入正确的邮箱');
      return;
    }
    if (verify && code.text.length != account.codeLength) {
      setState(() => error = '请输入 ${account.codeLength} 位验证码');
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      if (verify) {
        await account.login(address, code.text);
        if (mounted) {
          setState(() => busy = false);
          Navigator.of(context).pop();
        }
        return;
      }
      await account.send(address);
      if (!mounted) return;
      code.clear();
      sent = true;
      _countdown();
    } catch (e) {
      error = e is AccountError ? e.message : '无法完成登录，请重试';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !busy,
    child: Scaffold(
      appBar: AppBar(title: const Text('龙联账号')),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Text(
            sent ? '输入验证码' : '邮箱登录',
            style: Theme.of(context).textTheme.headlineMedium,
          ),
          const SizedBox(height: 12),
          Text(sent ? '验证码已发送至 ${email.text.trim()}' : '首次登录将自动注册龙联账号。'),
          const SizedBox(height: 24),
          if (!sent)
            TextField(
              key: const ValueKey('email'),
              controller: email,
              enabled: !busy,
              autofocus: true,
              autocorrect: false,
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.email],
              decoration: const InputDecoration(labelText: '邮箱地址'),
              onSubmitted: (_) => _submit(),
            )
          else ...[
            TextField(
              key: const ValueKey('code'),
              controller: code,
              enabled: !busy,
              autofocus: true,
              keyboardType: TextInputType.number,
              autofillHints: const [AutofillHints.oneTimeCode],
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(account.codeLength),
              ],
              decoration: InputDecoration(
                labelText: '${account.codeLength} 位验证码',
              ),
              onSubmitted: (_) => _submit(),
            ),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              children: [
                TextButton(
                  onPressed:
                      busy
                          ? null
                          : () => setState(() {
                            sent = false;
                            error = null;
                            code.clear();
                          }),
                  child: const Text('更换邮箱'),
                ),
                TextButton(
                  onPressed:
                      busy || seconds > 0 ? null : () => _submit(resend: true),
                  child: Text(seconds > 0 ? '${seconds}s 后重发' : '重新发送'),
                ),
              ],
            ),
          ],
          if (error != null)
            Text(
              error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: busy || !sent && seconds > 0 ? null : () => _submit(),
            child: Text(
              busy
                  ? '请稍候…'
                  : sent
                  ? '登录'
                  : seconds > 0
                  ? '${seconds}s 后重发'
                  : '获取验证码',
            ),
          ),
        ],
      ),
    ),
  );
}

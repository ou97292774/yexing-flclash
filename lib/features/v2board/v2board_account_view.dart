import 'dart:async';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/features/form/form_row.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'v2board_api.dart';
import 'v2board_models.dart';
import 'v2board_provider.dart';

enum _AuthMode { login, register, forget }

class V2BoardAccountView extends ConsumerStatefulWidget {
  const V2BoardAccountView({super.key});

  @override
  ConsumerState<V2BoardAccountView> createState() => _V2BoardAccountViewState();
}

class _V2BoardAccountViewState extends ConsumerState<V2BoardAccountView> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final state = ref.read(v2boardAccountProvider);
      if (!state.initialized) {
        unawaited(ref.read(v2boardAccountProvider.notifier).initialize());
      } else if (state.guestConfig == null) {
        unawaited(ref.read(v2boardAccountProvider.notifier).loadGuestConfig());
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final account = ref.watch(v2boardAccountProvider);
    if (!account.isLoggedIn) {
      return _AuthView(account: account);
    }
    return _AccountCenterView(account: account);
  }
}

class _AuthView extends ConsumerStatefulWidget {
  final V2BoardAccountState account;

  const _AuthView({required this.account});

  @override
  ConsumerState<_AuthView> createState() => _AuthViewState();
}

class _AuthViewState extends ConsumerState<_AuthView> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  final _emailCodeController = TextEditingController();
  final _inviteCodeController = TextEditingController();
  final _passwordFocus = FocusNode();
  final _confirmFocus = FocusNode();
  final _codeFocus = FocusNode();
  final _inviteFocus = FocusNode();

  _AuthMode _mode = _AuthMode.login;
  String? _localError;
  bool _sendingCode = false;
  int _countdown = 0;
  Timer? _countdownTimer;

  @override
  void dispose() {
    _countdownTimer?.cancel();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    _emailCodeController.dispose();
    _inviteCodeController.dispose();
    _passwordFocus.dispose();
    _confirmFocus.dispose();
    _codeFocus.dispose();
    _inviteFocus.dispose();
    super.dispose();
  }

  void _switchMode(_AuthMode mode) {
    if (_mode == mode) return;
    setState(() {
      _mode = mode;
      _localError = null;
    });
  }

  void _startCountdown() {
    _countdownTimer?.cancel();
    setState(() => _countdown = 60);
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_countdown <= 1) {
        timer.cancel();
        setState(() => _countdown = 0);
      } else {
        setState(() => _countdown--);
      }
    });
  }

  bool _isValidEmail(String email) {
    final at = email.indexOf('@');
    return at > 0 && at < email.length - 2 && email.contains('.', at);
  }

  Future<void> _handleSendCode() async {
    if (_sendingCode || _countdown > 0) return;
    final email = _emailController.text.trim();
    if (!_isValidEmail(email)) {
      setState(() => _localError = '请输入有效的邮箱地址');
      return;
    }
    setState(() {
      _sendingCode = true;
      _localError = null;
    });
    try {
      await ref.read(v2boardAccountProvider.notifier).sendEmailVerify(email);
      if (!mounted) return;
      _startCountdown();
      dialogs.showBanner('验证码已发送至邮箱，请查收', level: BannerLevel.success);
    } on V2BoardApiException catch (e) {
      if (!mounted) return;
      setState(() => _localError = e.message);
    } catch (e) {
      if (!mounted) return;
      setState(() => _localError = compactError(e));
    } finally {
      if (mounted) {
        setState(() => _sendingCode = false);
      }
    }
  }

  Future<void> _handleSubmit() async {
    if (widget.account.loading) return;
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    final confirmPassword = _confirmPasswordController.text;
    final emailCode = _emailCodeController.text.trim();
    final inviteCode = _inviteCodeController.text.trim();
    final guestConfig = widget.account.guestConfig;

    if (!_isValidEmail(email)) {
      setState(() => _localError = '请输入有效的邮箱地址');
      return;
    }
    if (password.length < 8) {
      setState(() => _localError = '密码长度不能少于 8 位');
      return;
    }
    if (_mode != _AuthMode.login && password != confirmPassword) {
      setState(() => _localError = '两次输入的密码不一致');
      return;
    }
    final needsEmailCode =
        _mode == _AuthMode.forget ||
        (_mode == _AuthMode.register && (guestConfig?.isEmailVerify ?? false));
    if (needsEmailCode && emailCode.isEmpty) {
      setState(() => _localError = '请输入邮箱验证码');
      return;
    }
    if (_mode == _AuthMode.register &&
        (guestConfig?.isInviteForce ?? false) &&
        inviteCode.isEmpty) {
      setState(() => _localError = '当前站点注册需要填写邀请码');
      return;
    }

    setState(() => _localError = null);
    final notifier = ref.read(v2boardAccountProvider.notifier);

    switch (_mode) {
      case _AuthMode.login:
        final ok = await notifier.login(email: email, password: password);
        if (ok && mounted) {
          dialogs.showBanner('登录成功，正在同步夜行订阅', level: BannerLevel.success);
        }
      case _AuthMode.register:
        final ok = await notifier.register(
          email: email,
          password: password,
          inviteCode: inviteCode,
          emailCode: emailCode,
        );
        if (ok && mounted) {
          dialogs.showBanner('注册并登录成功', level: BannerLevel.success);
        }
      case _AuthMode.forget:
        final ok = await notifier.forgetPassword(
          email: email,
          password: password,
          emailCode: emailCode,
        );
        if (ok && mounted) {
          dialogs.showBanner('密码重置成功，请使用新密码登录', level: BannerLevel.success);
          _passwordController.clear();
          _confirmPasswordController.clear();
          _emailCodeController.clear();
          _switchMode(_AuthMode.login);
        }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final guestConfig = widget.account.guestConfig;
    final showEmailCode =
        _mode == _AuthMode.forget ||
        (_mode == _AuthMode.register && (guestConfig?.isEmailVerify ?? false));
    final errorMessage = _localError ?? widget.account.error;
    final whitelist = guestConfig?.emailWhitelistSuffix ?? const [];

    return Scaffold(
      title: yexingProfileLabel,
      isLoading: widget.account.loading,
      body: ListView(
        padding: context.listInsets.page().copyWith(
          top: context.contentTopPadding + 16,
          bottom: 32 + context.bottomInset,
        ),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildHeader(context, guestConfig),
                  const SizedBox(height: 20),
                  _buildModeTabs(context),
                  const SizedBox(height: 16),
                  generateSection(
                    items: [
                      FormRow(
                        title: '邮箱',
                        trailing: FormRowTextField(
                          controller: _emailController,
                          hintText: whitelist.isNotEmpty
                              ? '支持 ${whitelist.take(2).join(' / ')}'
                              : '请输入邮箱地址',
                          keyboardType: TextInputType.emailAddress,
                          textInputAction: TextInputAction.next,
                          autocorrect: false,
                          onFieldSubmitted: (_) =>
                              _passwordFocus.requestFocus(),
                        ),
                      ),
                      if (showEmailCode)
                        FormRow(
                          title: '邮箱验证码',
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            spacing: 8,
                            children: [
                              Flexible(
                                child: FormRowTextField(
                                  controller: _emailCodeController,
                                  focusNode: _codeFocus,
                                  hintText: '输入验证码',
                                  textInputAction: TextInputAction.next,
                                  autocorrect: false,
                                  onFieldSubmitted: (_) =>
                                      _passwordFocus.requestFocus(),
                                ),
                              ),
                              TonalButton(
                                size: TonalButtonSize.compact,
                                label: _countdown > 0
                                    ? '${_countdown}s'
                                    : (_sendingCode ? '发送中' : '获取验证码'),
                                onPressed: _sendingCode || _countdown > 0
                                    ? null
                                    : _handleSendCode,
                              ),
                            ],
                          ),
                        ),
                      FormRow(
                        title: _mode == _AuthMode.forget ? '新密码' : '密码',
                        trailing: FormRowSecretTextField(
                          controller: _passwordController,
                          focusNode: _passwordFocus,
                          hintText: '至少 8 位密码',
                          textInputAction: _mode == _AuthMode.login
                              ? TextInputAction.done
                              : TextInputAction.next,
                          onFieldSubmitted: (_) {
                            if (_mode == _AuthMode.login) {
                              unawaited(_handleSubmit());
                            } else {
                              _confirmFocus.requestFocus();
                            }
                          },
                        ),
                      ),
                      if (_mode != _AuthMode.login)
                        FormRow(
                          title: '确认密码',
                          trailing: FormRowSecretTextField(
                            controller: _confirmPasswordController,
                            focusNode: _confirmFocus,
                            hintText: '再次输入密码',
                            textInputAction: _mode == _AuthMode.register
                                ? TextInputAction.next
                                : TextInputAction.done,
                            onFieldSubmitted: (_) {
                              if (_mode == _AuthMode.register) {
                                _inviteFocus.requestFocus();
                              } else {
                                unawaited(_handleSubmit());
                              }
                            },
                          ),
                        ),
                      if (_mode == _AuthMode.register)
                        FormRow(
                          title: (guestConfig?.isInviteForce ?? false)
                              ? '邀请码（必填）'
                              : '邀请码（选填）',
                          trailing: FormRowTextField(
                            controller: _inviteCodeController,
                            focusNode: _inviteFocus,
                            hintText: (guestConfig?.isInviteForce ?? false)
                                ? '请输入邀请码'
                                : '可留空',
                            textInputAction: TextInputAction.done,
                            autocorrect: false,
                            onFieldSubmitted: (_) => unawaited(_handleSubmit()),
                          ),
                        ),
                    ],
                  ),
                  if (errorMessage != null && errorMessage.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    DecoratedBox(
                      decoration: ShapeDecoration(
                        color: colorScheme.errorContainer,
                        shape: AppShape.lg,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        child: Text(
                          errorMessage,
                          style: AppTextStyle.footnote
                              .of(context)
                              .copyWith(color: colorScheme.onErrorContainer),
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 20),
                  ElasticButton(
                    child: FilledButton(
                      onPressed: widget.account.loading ? null : _handleSubmit,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Text(
                          switch (_mode) {
                            _AuthMode.login =>
                              widget.account.loading ? '正在登录…' : '登录夜行账号',
                            _AuthMode.register =>
                              widget.account.loading ? '正在注册…' : '注册并登录',
                            _AuthMode.forget =>
                              widget.account.loading ? '正在重置…' : '重置密码',
                          },
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    '本客户端已锁定为夜行专属客户端，登录后将自动同步您的订阅节点。',
                    textAlign: TextAlign.center,
                    style: AppTextStyle.footnote
                        .of(context)
                        .copyWith(color: colorScheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(BuildContext context, V2BoardGuestConfig? guestConfig) {
    final colorScheme = context.colorScheme;
    final subtitle = guestConfig?.appDescription?.isNotEmpty == true
        ? guestConfig!.appDescription!
        : '夜行专属客户端 · 登录后自动同步订阅';
    return Column(
      children: [
        DecoratedBox(
          decoration: ShapeDecoration(
            color: context.raisedSurfaceLevel.colorOf(colorScheme),
            shape: AppShape.all(AppCorner.fit(76)),
          ),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Image.asset(
              'assets/images/icon.png',
              width: 52,
              height: 52,
            ),
          ),
        ),
        const SizedBox(height: 14),
        Text(
          yexingProfileLabel,
          style: AppTextStyle.title2.of(context, emphasized: true),
        ),
        const SizedBox(height: 4),
        Text(
          subtitle,
          textAlign: TextAlign.center,
          style: AppTextStyle.subheadline
              .of(context)
              .copyWith(color: colorScheme.onSurfaceVariant),
        ),
      ],
    );
  }

  Widget _buildModeTabs(BuildContext context) {
    final colorScheme = context.colorScheme;
    const tabs = [
      (_AuthMode.login, '登录'),
      (_AuthMode.register, '注册'),
      (_AuthMode.forget, '找回密码'),
    ];
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: context.raisedSurfaceLevel.colorOf(colorScheme),
        shape: AppShape.full,
      ),
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Row(
          children: [
            for (final (mode, label) in tabs)
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _switchMode(mode),
                  child: DecoratedBox(
                    decoration: ShapeDecoration(
                      color: _mode == mode
                          ? colorScheme.primary
                          : Colors.transparent,
                      shape: AppShape.full,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text(
                        label,
                        textAlign: TextAlign.center,
                        style: AppTextStyle.subheadline
                            .of(context, emphasized: _mode == mode)
                            .copyWith(
                              color: _mode == mode
                                  ? colorScheme.onPrimary
                                  : colorScheme.onSurfaceVariant,
                            ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _AccountCenterView extends ConsumerStatefulWidget {
  final V2BoardAccountState account;

  const _AccountCenterView({required this.account});

  @override
  ConsumerState<_AccountCenterView> createState() => _AccountCenterViewState();
}

class _AccountCenterViewState extends ConsumerState<_AccountCenterView> {
  int? _purchasingPlanId;
  bool _openingPortal = false;

  Future<void> _handleRefreshAndSync() async {
    await ref
        .read(v2boardAccountProvider.notifier)
        .refreshAccount(syncSubscription: true, silent: false);
  }

  Future<void> _handleResetSubscription() async {
    final confirmed = await dialogs.showMessage(
      title: '重置订阅链接',
      message: const TextSpan(
        text: '重置后旧的订阅链接将立即失效，客户端会自动为您同步新的订阅地址。确定要继续吗？',
      ),
      destructive: true,
      confirmText: '确认重置',
    );
    if (confirmed != true || !mounted) return;
    await ref.read(v2boardAccountProvider.notifier).resetSubscriptionLink();
  }

  Future<void> _handleLogout() async {
    final confirmed = await dialogs.showMessage(
      title: '退出登录',
      message: const TextSpan(
        text: '退出后将停止当前代理并清除本地夜行订阅配置。确定退出吗？',
      ),
      destructive: true,
      confirmText: '退出登录',
    );
    if (confirmed != true || !mounted) return;
    await ref.read(v2boardAccountProvider.notifier).logout();
  }

  Future<void> _handleOpenQuickPurchase({int? planId}) async {
    if (_purchasingPlanId != null || _openingPortal) return;
    setState(() {
      if (planId != null) {
        _purchasingPlanId = planId;
      } else {
        _openingPortal = true;
      }
    });
    try {
      await ref
          .read(v2boardAccountProvider.notifier)
          .openQuickPurchase(planId: planId);
    } finally {
      if (mounted) {
        setState(() {
          _purchasingPlanId = null;
          _openingPortal = false;
        });
      }
    }
  }

  Future<void> _showNoticeDetail(V2BoardNotice notice) async {
    await dialogs.showCommonDialog<void>(
      child: Builder(
        builder: (context) {
          final colorScheme = context.colorScheme;
          return AlertDialog(
            title: notice.title,
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('关闭'),
              ),
            ],
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              spacing: 10,
              children: [
                if (notice.createdAt != null)
                  Text(
                    formatUnixTimestamp(notice.createdAt),
                    style: AppTextStyle.caption1
                        .of(context)
                        .copyWith(color: colorScheme.onSurfaceVariant),
                  ),
                SelectableText(
                  notice.plainContent.isEmpty ? '暂无内容' : notice.plainContent,
                  style: AppTextStyle.subheadline
                      .of(context)
                      .copyWith(height: 1.55),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final account = widget.account;
    final busy = account.loading || account.syncingSubscription;
    final visiblePlans = [
      for (final plan in account.plans)
        if (plan.show) plan,
    ];

    return Scaffold(
      title: '夜行账号',
      isLoading: busy,
      iconActions: [
        IconButtonData(
          glyph: AppGlyphs.sync,
          tooltip: '刷新并同步订阅',
          isLoading: busy,
          onPressed: _handleRefreshAndSync,
        ),
      ],
      body: ListView(
        padding: context.listInsets.page().copyWith(
          top: context.contentTopPadding + 8,
          bottom: 32 + context.bottomInset,
        ),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 880),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 16,
                children: [
                  _buildOverviewCard(context, account),
                  _buildNoticesSection(context, account.notices),
                  _buildPlansSection(context, visiblePlans),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOverviewCard(BuildContext context, V2BoardAccountState account) {
    final colorScheme = context.colorScheme;
    final userInfo = account.userInfo;
    final subscribe = account.subscribe;
    final hasPlan = account.activePlanId != null;
    final statusBadge = _statusBadge(context, account, hasPlan: hasPlan);
    final balanceText = formatCnyCents(userInfo?.balance ?? 0);
    final commissionCents = userInfo?.commissionBalance ?? 0;

    return Card(
      radius: AppCorner.xl,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 16,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 12,
              children: [
                DecoratedBox(
                  decoration: ShapeDecoration(
                    color: colorScheme.primary.opacity15,
                    shape: AppShape.lg,
                  ),
                  child: SizedBox.square(
                    dimension: 46,
                    child: Center(
                      child: GlyphIcon(
                        AppGlyphs.account,
                        size: 24,
                        color: colorScheme.primary,
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 4,
                    children: [
                      Text(
                        account.email.isEmpty ? '夜行用户' : account.email,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyle.headline.of(
                          context,
                          emphasized: true,
                        ),
                      ),
                      Text(
                        '当前套餐：${account.planDisplayName}',
                        style: AppTextStyle.subheadline
                            .of(context)
                            .copyWith(color: colorScheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
                statusBadge,
              ],
            ),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                _MetricTile(
                  label: '到期时间',
                  value: formatExpiryStatus(
                    account.expiredAt,
                    hasPlan: hasPlan,
                  ),
                ),
                _MetricTile(
                  label: '账户余额',
                  value: commissionCents > 0
                      ? '$balanceText（佣金 ${formatCnyCents(commissionCents)}）'
                      : balanceText,
                ),
                _MetricTile(
                  label: '剩余流量',
                  value: account.totalBytes > 0
                      ? formatTrafficBytes(account.remainingBytes)
                      : '暂无流量',
                ),
              ],
            ),
            _TrafficUsageBar(
              usedBytes: account.usedBytes,
              totalBytes: account.totalBytes,
              ratio: account.usageRatio,
              resetDay: subscribe?.resetDay,
            ),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                ElasticButton(
                  child: FilledButton(
                    onPressed: account.loading || account.syncingSubscription
                        ? null
                        : _handleRefreshAndSync,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 6,
                      children: [
                        const GlyphIcon(AppGlyphs.sync, size: 16, fill: 1),
                        Text(
                          account.syncingSubscription ? '正在同步…' : '同步订阅',
                        ),
                      ],
                    ),
                  ),
                ),
                TonalButton(
                  size: TonalButtonSize.bar,
                  glyph: AppGlyphs.openExternal,
                  label: _openingPortal ? '正在跳转…' : '免密进官网',
                  onPressed: _openingPortal
                      ? null
                      : () => _handleOpenQuickPurchase(),
                ),
                TonalButton(
                  size: TonalButtonSize.bar,
                  glyph: AppGlyphs.reset,
                  label: '重置订阅链接',
                  onPressed: account.loading || account.syncingSubscription
                      ? null
                      : _handleResetSubscription,
                ),
                ElasticButton(
                  child: OutlinedButton(
                    onPressed: _handleLogout,
                    child: Text(
                      '退出登录',
                      style: AppTextStyle.subheadline
                          .of(context)
                          .copyWith(color: colorScheme.error),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _statusBadge(
    BuildContext context,
    V2BoardAccountState account, {
    required bool hasPlan,
  }) {
    final colorScheme = context.colorScheme;
    final (String label, Color bg, Color fg) = switch ((
      account.userInfo?.banned ?? false,
      hasPlan,
      account.isExpired,
    )) {
      (true, _, _) => (
        '账号已封禁',
        colorScheme.errorContainer,
        colorScheme.onErrorContainer,
      ),
      (false, false, _) => (
        '未购套餐',
        colorScheme.warningContainer,
        colorScheme.onWarningContainer,
      ),
      (false, true, true) => (
        '套餐已过期',
        colorScheme.errorContainer,
        colorScheme.onErrorContainer,
      ),
      _ => (
        '服务正常',
        colorScheme.successContainer,
        colorScheme.onSuccessContainer,
      ),
    };
    return TonalChip(label: label, color: bg, foregroundColor: fg);
  }

  Widget _buildNoticesSection(
    BuildContext context,
    List<V2BoardNotice> notices,
  ) {
    final colorScheme = context.colorScheme;
    if (notices.isEmpty) {
      return generateSection(
        title: '站点公告',
        items: [
          ListItem(
            leading: const GlyphIcon(AppGlyphs.info),
            title: Text(
              '暂无站点公告',
              style: AppTextStyle.subheadline
                  .of(context)
                  .copyWith(color: colorScheme.onSurfaceVariant),
            ),
          ),
        ],
      );
    }
    return generateSection(
      title: '站点公告',
      items: [
        for (final notice in notices)
          ListItem(
            leading: const GlyphIcon(AppGlyphs.info),
            title: Text(
              notice.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: Text(
              notice.plainContent.isEmpty
                  ? formatUnixTimestamp(notice.createdAt, dateOnly: true)
                  : notice.plainContent,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            trailing: const GlyphIcon(AppGlyphs.chevronForward),
            onTap: () => unawaited(_showNoticeDetail(notice)),
          ),
      ],
    );
  }

  Widget _buildPlansSection(BuildContext context, List<V2BoardPlan> plans) {
    final colorScheme = context.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '套餐列表',
                style: AppTextStyle.headline.of(context, emphasized: true),
              ),
              Text(
                '点击购买免密跳转官网下单',
                style: AppTextStyle.footnote
                    .of(context)
                    .copyWith(color: colorScheme.onSurfaceVariant),
              ),
            ],
          ),
        ),
        if (plans.isEmpty)
          Card(
            radius: AppCorner.xl,
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Text(
                '暂无可购买套餐，可点击上方“免密进官网”查看',
                style: AppTextStyle.subheadline
                    .of(context)
                    .copyWith(color: colorScheme.onSurfaceVariant),
              ),
            ),
          )
        else
          for (final plan in plans) _buildPlanCard(context, plan),
      ],
    );
  }

  Widget _buildPlanCard(BuildContext context, V2BoardPlan plan) {
    final colorScheme = context.colorScheme;
    final prices = plan.availablePrices;
    final isPurchasing = _purchasingPlanId == plan.id;
    final isCurrent = widget.account.activePlanId == plan.id;

    return Card(
      radius: AppCorner.xl,
      isSelected: isCurrent,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 10,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 6,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            plan.name,
                            style: AppTextStyle.headline.of(
                              context,
                              emphasized: true,
                            ),
                          ),
                          if (isCurrent)
                            TonalChip(
                              label: '当前套餐',
                              color: colorScheme.primary.opacity15,
                              foregroundColor: colorScheme.primary,
                            ),
                        ],
                      ),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          TonalChip(
                            label: plan.transferEnableGb > 0
                                ? '${plan.transferEnableGb} GB 流量'
                                : '流量以官网为准',
                            color: context.raisedSurfaceLevel.colorOf(
                              colorScheme,
                            ),
                            foregroundColor: colorScheme.onSurfaceVariant,
                          ),
                          if (plan.speedLimitMbps != null &&
                              plan.speedLimitMbps! > 0)
                            TonalChip(
                              label: '限速 ${plan.speedLimitMbps} Mbps',
                              color: context.raisedSurfaceLevel.colorOf(
                                colorScheme,
                              ),
                              foregroundColor: colorScheme.onSurfaceVariant,
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                ElasticButton(
                  child: FilledButton(
                    onPressed: _purchasingPlanId != null || _openingPortal
                        ? null
                        : () => _handleOpenQuickPurchase(planId: plan.id),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 6,
                      children: [
                        const GlyphIcon(
                          AppGlyphs.openExternal,
                          size: 16,
                          fill: 1,
                        ),
                        Text(
                          isPurchasing
                              ? '跳转中…'
                              : (isCurrent ? '续费套餐' : '立即购买'),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            if (plan.plainContent.isNotEmpty)
              Text(
                plan.plainContent,
                style: AppTextStyle.subheadline
                    .of(context)
                    .copyWith(color: colorScheme.onSurfaceVariant, height: 1.5),
              ),
            if (prices.isNotEmpty)
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final price in prices)
                    DecoratedBox(
                      decoration: ShapeDecoration(
                        color: context.raisedSurfaceLevel.colorOf(colorScheme),
                        shape: AppShape.md,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        child: Text(
                          '${price.label} ${formatCnyCents(price.priceCents)}',
                          style: AppTextStyle.footnote.of(
                            context,
                            emphasized: true,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  final String label;
  final String value;

  const _MetricTile({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: context.raisedSurfaceLevel.colorOf(colorScheme),
        shape: AppShape.lg,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          spacing: 2,
          children: [
            Text(
              label,
              style: AppTextStyle.caption1
                  .of(context)
                  .copyWith(color: colorScheme.onSurfaceVariant),
            ),
            Text(
              value,
              style: AppTextStyle.subheadline.of(context, emphasized: true),
            ),
          ],
        ),
      ),
    );
  }
}

class _TrafficUsageBar extends StatelessWidget {
  final int usedBytes;
  final int totalBytes;
  final double ratio;
  final int? resetDay;

  const _TrafficUsageBar({
    required this.usedBytes,
    required this.totalBytes,
    required this.ratio,
    this.resetDay,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final percent = (ratio * 100).round();
    final progressColor = ratio >= 0.9
        ? colorScheme.warning
        : colorScheme.primary;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 6,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              '流量使用：$percent%${resetDay != null ? '（每月 $resetDay 日重置）' : ''}',
              style: AppTextStyle.footnote
                  .of(context)
                  .copyWith(color: colorScheme.onSurfaceVariant),
            ),
            Text(
              '${formatTrafficBytes(usedBytes)} / ${formatTrafficBytes(totalBytes)}',
              style: AppTextStyle.footnote.of(context, emphasized: true),
            ),
          ],
        ),
        SizedBox(
          height: 8,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final fillWidth = constraints.maxWidth * ratio;
              return Stack(
                children: [
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: ShapeDecoration(
                        color: context.raisedSurfaceLevel.colorOf(colorScheme),
                        shape: AppShape.full,
                      ),
                    ),
                  ),
                  if (fillWidth > 0)
                    SizedBox(
                      width: fillWidth,
                      height: 8,
                      child: DecoratedBox(
                        decoration: ShapeDecoration(
                          color: progressColor,
                          shape: AppShape.full,
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

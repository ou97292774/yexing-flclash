import 'dart:async';
import 'dart:convert';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import 'v2board_api.dart';
import 'v2board_models.dart';

final v2boardApiClientProvider = Provider<V2BoardApiClient>(
  (ref) => V2BoardApiClient(),
);

final v2boardAccountProvider =
    NotifierProvider<V2BoardAccountNotifier, V2BoardAccountState>(
      V2BoardAccountNotifier.new,
    );

class V2BoardAccountNotifier extends Notifier<V2BoardAccountState> {
  V2BoardApiClient get _api => ref.read(v2boardApiClientProvider);

  @override
  V2BoardAccountState build() => const V2BoardAccountState();

  Future<V2BoardSession?> _loadSession() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(yexingSessionPrefKey);
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final session = V2BoardSession.fromJson(
        Map<String, dynamic>.from(decoded),
      );
      return session.authData.isEmpty ? null : session;
    } catch (e) {
      commonPrint.log(
        'load yexing session error: ${compactError(e)}',
        logLevel: LogLevel.warning,
      );
      return null;
    }
  }

  Future<void> _saveSession(V2BoardSession? session) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (session == null) {
        await prefs.remove(yexingSessionPrefKey);
      } else {
        await prefs.setString(
          yexingSessionPrefKey,
          jsonEncode(session.toJson()),
        );
      }
    } catch (e) {
      commonPrint.log(
        'save yexing session error: ${compactError(e)}',
        logLevel: LogLevel.warning,
      );
    }
  }

  Future<void> initialize() async {
    if (state.initialized) return;
    final session = await _loadSession();
    state = state.copyWith(initialized: true, session: session);
    unawaited(loadGuestConfig());
    if (session != null) {
      await refreshAccount(syncSubscription: true, silent: true);
    } else {
      await ref.read(profilesActionProvider.notifier).clearAllProfiles();
      ref.read(currentPageLabelProvider.notifier).toPage(PageLabel.account);
    }
  }

  Future<void> loadGuestConfig() async {
    try {
      final config = await _api.fetchGuestConfig();
      state = state.copyWith(guestConfig: config);
    } catch (e) {
      commonPrint.log(
        'fetch v2board guest config error: ${compactError(e)}',
        logLevel: LogLevel.warning,
      );
    }
  }

  Future<void> sendEmailVerify(String email) async {
    await _api.sendEmailVerify(email);
  }

  Future<bool> login({
    required String email,
    required String password,
  }) async {
    state = state.copyWith(loading: true, clearError: true);
    try {
      final session = await _api.login(email: email, password: password);
      await _saveSession(session);
      state = state.copyWith(
        initialized: true,
        session: session,
        loading: false,
        clearError: true,
      );
      await refreshAccount(syncSubscription: true, silent: false);
      return true;
    } catch (e) {
      state = state.copyWith(loading: false, error: _errorText(e));
      return false;
    }
  }

  Future<bool> register({
    required String email,
    required String password,
    String? inviteCode,
    String? emailCode,
  }) async {
    state = state.copyWith(loading: true, clearError: true);
    try {
      final session = await _api.register(
        email: email,
        password: password,
        inviteCode: inviteCode,
        emailCode: emailCode,
      );
      await _saveSession(session);
      state = state.copyWith(
        initialized: true,
        session: session,
        loading: false,
        clearError: true,
      );
      await refreshAccount(syncSubscription: true, silent: false);
      return true;
    } catch (e) {
      state = state.copyWith(loading: false, error: _errorText(e));
      return false;
    }
  }

  Future<bool> forgetPassword({
    required String email,
    required String password,
    required String emailCode,
  }) async {
    state = state.copyWith(loading: true, clearError: true);
    try {
      await _api.forgetPassword(
        email: email,
        password: password,
        emailCode: emailCode,
      );
      state = state.copyWith(loading: false, clearError: true);
      return true;
    } catch (e) {
      state = state.copyWith(loading: false, error: _errorText(e));
      return false;
    }
  }

  Future<bool> refreshAccount({
    bool syncSubscription = false,
    bool silent = false,
  }) async {
    final session = state.session;
    if (session == null || session.authData.isEmpty) {
      return false;
    }
    state = state.copyWith(loading: true, clearError: true);
    try {
      final authData = session.authData;
      final userInfoFuture = _api.fetchUserInfo(authData);
      final subscribeFuture = _api.fetchSubscribe(authData);
      final noticesFuture = _api.fetchNotices(authData).catchError(
        (Object _) => state.notices,
      );
      final plansFuture = _api.fetchPlans(authData).catchError(
        (Object _) => state.plans,
      );

      final userInfo = await userInfoFuture;
      final subscribe = await subscribeFuture;
      final notices = await noticesFuture;
      final plans = await plansFuture;

      state = state.copyWith(
        loading: false,
        userInfo: userInfo,
        subscribe: subscribe,
        notices: notices,
        plans: plans,
        lastSyncedAt: DateTime.now(),
        clearError: true,
      );

      if (syncSubscription) {
        await syncCurrentSubscription(silent: silent);
      }
      return true;
    } on V2BoardApiException catch (e) {
      if (e.isUnauthorized) {
        await _handleExpiredSession(silent: silent);
        return false;
      }
      state = state.copyWith(loading: false, error: e.message);
      if (!silent) {
        dialogs.showBanner(e.message, level: BannerLevel.error);
      }
      return false;
    } catch (e) {
      final message = _errorText(e);
      state = state.copyWith(loading: false, error: message);
      if (!silent) {
        dialogs.showBanner(message, level: BannerLevel.error);
      }
      return false;
    }
  }

  Future<bool> syncCurrentSubscription({bool silent = false}) async {
    var subscribe = state.subscribe;
    final session = state.session;
    if (subscribe == null && session != null && session.authData.isNotEmpty) {
      try {
        subscribe = await _api.fetchSubscribe(session.authData);
        state = state.copyWith(subscribe: subscribe);
      } catch (e) {
        if (!silent) {
          dialogs.showBanner(_errorText(e), level: BannerLevel.error);
        }
        return false;
      }
    }
    if (subscribe == null || subscribe.subscribeUrl.trim().isEmpty) {
      if (!silent) {
        dialogs.showBanner('当前账号暂无可用订阅链接，请先购买套餐', level: BannerLevel.warning);
      }
      return false;
    }
    state = state.copyWith(syncingSubscription: true, clearError: true);
    try {
      final fallbackInfo = SubscriptionInfo(
        upload: subscribe.upload,
        download: subscribe.download,
        total: subscribe.transferEnable,
        expire: subscribe.expiredAt ?? 0,
      );
      final ok = await ref
          .read(profilesActionProvider.notifier)
          .syncYexingSubscription(
            url: subscribe.subscribeUrl,
            label: subscribe.planName?.isNotEmpty == true
                ? '$yexingProfileLabel · ${subscribe.planName}'
                : yexingProfileLabel,
            fallbackSubscriptionInfo: fallbackInfo,
            silent: silent,
          );
      state = state.copyWith(
        syncingSubscription: false,
        lastSyncedAt: ok ? DateTime.now() : state.lastSyncedAt,
      );
      if (ok && !silent) {
        dialogs.showBanner('订阅已同步并应用', level: BannerLevel.success);
      }
      return ok;
    } catch (e) {
      final message = _errorText(e);
      state = state.copyWith(syncingSubscription: false, error: message);
      if (!silent) {
        dialogs.showBanner('同步订阅失败：$message', level: BannerLevel.error);
      }
      return false;
    }
  }

  Future<bool> resetSubscriptionLink() async {
    final session = state.session;
    if (session == null || session.authData.isEmpty) {
      return false;
    }
    state = state.copyWith(loading: true, clearError: true);
    try {
      await _api.resetSubscriptionLink(session.authData);
      dialogs.showBanner('订阅链接已重置，正在同步新配置…', level: BannerLevel.info);
      final refreshed = await refreshAccount(
        syncSubscription: true,
        silent: false,
      );
      return refreshed;
    } on V2BoardApiException catch (e) {
      if (e.isUnauthorized) {
        await _handleExpiredSession(silent: false);
        return false;
      }
      state = state.copyWith(loading: false, error: e.message);
      dialogs.showBanner(e.message, level: BannerLevel.error);
      return false;
    } catch (e) {
      final message = _errorText(e);
      state = state.copyWith(loading: false, error: message);
      dialogs.showBanner(message, level: BannerLevel.error);
      return false;
    }
  }

  Future<void> openQuickPurchase({int? planId}) async {
    final session = state.session;
    if (session == null || session.authData.isEmpty) {
      dialogs.showBanner('请先登录夜行账号', level: BannerLevel.warning);
      return;
    }
    try {
      final redirect = planId != null ? 'plan/$planId' : 'plan';
      final url = await _api.getQuickLoginUrl(
        session.authData,
        redirect: redirect,
      );
      final launched = await launchUrl(
        Uri.parse(url),
        mode: LaunchMode.externalApplication,
      );
      if (!launched) {
        dialogs.showBanner('未能打开浏览器，请手动访问夜行官网', level: BannerLevel.error);
      }
    } on V2BoardApiException catch (e) {
      if (e.isUnauthorized) {
        await _handleExpiredSession(silent: false);
        return;
      }
      dialogs.showBanner(e.message, level: BannerLevel.error);
    } catch (e) {
      dialogs.showBanner(_errorText(e), level: BannerLevel.error);
    }
  }

  Future<void> logout() async {
    await ref.read(setupActionProvider.notifier).setRunning(false);
    await ref.read(profilesActionProvider.notifier).clearAllProfiles();
    await _saveSession(null);
    state = state.copyWith(
      loading: false,
      syncingSubscription: false,
      clearError: true,
      clearSession: true,
      clearAccountData: true,
    );
    ref.read(currentPageLabelProvider.notifier).toPage(PageLabel.account);
    dialogs.showBanner('已退出夜行账号', level: BannerLevel.info);
  }

  Future<void> _handleExpiredSession({required bool silent}) async {
    await _saveSession(null);
    state = state.copyWith(
      loading: false,
      syncingSubscription: false,
      clearSession: true,
      clearAccountData: true,
      error: '登录状态已失效，请重新登录',
    );
    if (!silent) {
      dialogs.showBanner('登录状态已失效，请重新登录', level: BannerLevel.warning);
    }
  }

  String _errorText(Object error) {
    if (error is V2BoardApiException) return error.message;
    return compactError(error);
  }
}

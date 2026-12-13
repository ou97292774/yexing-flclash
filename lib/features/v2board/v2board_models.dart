import 'package:flutter/foundation.dart';

const yexingBaseUrl = 'https://ss.yexing.cfd';
const yexingProfileLabel = '夜行';
const yexingSessionPrefKey = 'yexing_v2board_session';

int _parseInt(Object? value, [int fallback = 0]) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) {
    return int.tryParse(value) ?? double.tryParse(value)?.toInt() ?? fallback;
  }
  return fallback;
}

int? _parseNullableInt(Object? value) {
  if (value == null) return null;
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return null;
    return int.tryParse(trimmed) ?? double.tryParse(trimmed)?.toInt();
  }
  return null;
}

bool _parseBool(Object? value) {
  if (value is bool) return value;
  if (value is num) return value != 0;
  if (value is String) {
    final lower = value.toLowerCase();
    return lower == '1' || lower == 'true';
  }
  return false;
}

String _parseString(Object? value, [String fallback = '']) {
  if (value == null) return fallback;
  return value.toString();
}

String? _parseNullableString(Object? value) {
  if (value == null) return null;
  final text = value.toString().trim();
  return text.isEmpty ? null : text;
}

@immutable
class V2BoardSession {
  final String email;
  final String authData;
  final String token;

  const V2BoardSession({
    required this.email,
    required this.authData,
    required this.token,
  });

  factory V2BoardSession.fromJson(Map<String, dynamic> json) {
    return V2BoardSession(
      email: _parseString(json['email']),
      authData: _parseString(json['auth_data'] ?? json['authData']),
      token: _parseString(json['token']),
    );
  }

  Map<String, dynamic> toJson() => {
    'email': email,
    'auth_data': authData,
    'token': token,
  };
}

@immutable
class V2BoardGuestConfig {
  final bool isEmailVerify;
  final bool isInviteForce;
  final bool isRecaptcha;
  final List<String> emailWhitelistSuffix;
  final String? tosUrl;
  final String? appDescription;

  const V2BoardGuestConfig({
    this.isEmailVerify = false,
    this.isInviteForce = false,
    this.isRecaptcha = false,
    this.emailWhitelistSuffix = const [],
    this.tosUrl,
    this.appDescription,
  });

  factory V2BoardGuestConfig.fromJson(Map<String, dynamic> json) {
    final rawWhitelist = json['email_whitelist_suffix'];
    final suffixes = <String>[];
    if (rawWhitelist is List) {
      for (final item in rawWhitelist) {
        final text = item?.toString().trim() ?? '';
        if (text.isNotEmpty) {
          suffixes.add(text);
        }
      }
    }
    return V2BoardGuestConfig(
      isEmailVerify: _parseBool(json['is_email_verify']),
      isInviteForce: _parseBool(json['is_invite_force']),
      isRecaptcha: _parseBool(json['is_recaptcha']),
      emailWhitelistSuffix: suffixes,
      tosUrl: _parseNullableString(json['tos_url']),
      appDescription: _parseNullableString(json['app_description']),
    );
  }
}

@immutable
class V2BoardUserInfo {
  final String email;
  final int transferEnable;
  final int? expiredAt;
  final int balance;
  final int commissionBalance;
  final int? planId;
  final bool banned;
  final int? lastLoginAt;
  final int? createdAt;
  final String? uuid;

  const V2BoardUserInfo({
    required this.email,
    this.transferEnable = 0,
    this.expiredAt,
    this.balance = 0,
    this.commissionBalance = 0,
    this.planId,
    this.banned = false,
    this.lastLoginAt,
    this.createdAt,
    this.uuid,
  });

  factory V2BoardUserInfo.fromJson(Map<String, dynamic> json) {
    return V2BoardUserInfo(
      email: _parseString(json['email']),
      transferEnable: _parseInt(json['transfer_enable']),
      expiredAt: _parseNullableInt(json['expired_at']),
      balance: _parseInt(json['balance']),
      commissionBalance: _parseInt(json['commission_balance']),
      planId: _parseNullableInt(json['plan_id']),
      banned: _parseBool(json['banned']),
      lastLoginAt: _parseNullableInt(json['last_login_at']),
      createdAt: _parseNullableInt(json['created_at']),
      uuid: _parseNullableString(json['uuid']),
    );
  }
}

@immutable
class V2BoardSubscribe {
  final int? planId;
  final String? planName;
  final String token;
  final String subscribeUrl;
  final int upload;
  final int download;
  final int transferEnable;
  final int? expiredAt;
  final int? resetDay;
  final String email;

  const V2BoardSubscribe({
    this.planId,
    this.planName,
    this.token = '',
    this.subscribeUrl = '',
    this.upload = 0,
    this.download = 0,
    this.transferEnable = 0,
    this.expiredAt,
    this.resetDay,
    this.email = '',
  });

  factory V2BoardSubscribe.fromJson(Map<String, dynamic> json) {
    final plan = json['plan'];
    final planName = plan is Map ? _parseNullableString(plan['name']) : null;
    return V2BoardSubscribe(
      planId: _parseNullableInt(json['plan_id']),
      planName: planName,
      token: _parseString(json['token']),
      subscribeUrl: _parseString(json['subscribe_url']),
      upload: _parseInt(json['u']),
      download: _parseInt(json['d']),
      transferEnable: _parseInt(json['transfer_enable']),
      expiredAt: _parseNullableInt(json['expired_at']),
      resetDay: _parseNullableInt(json['reset_day']),
      email: _parseString(json['email']),
    );
  }
}

@immutable
class V2BoardNotice {
  final int id;
  final String title;
  final String content;
  final List<String> tags;
  final String? imgUrl;
  final int? createdAt;
  final int? updatedAt;

  const V2BoardNotice({
    required this.id,
    required this.title,
    required this.content,
    this.tags = const [],
    this.imgUrl,
    this.createdAt,
    this.updatedAt,
  });

  factory V2BoardNotice.fromJson(Map<String, dynamic> json) {
    final rawTags = json['tags'];
    final tags = <String>[];
    if (rawTags is List) {
      for (final tag in rawTags) {
        final text = tag?.toString().trim() ?? '';
        if (text.isNotEmpty) {
          tags.add(text);
        }
      }
    }
    return V2BoardNotice(
      id: _parseInt(json['id']),
      title: _parseString(json['title']),
      content: _parseString(json['content']),
      tags: tags,
      imgUrl: _parseNullableString(json['img_url']),
      createdAt: _parseNullableInt(json['created_at']),
      updatedAt: _parseNullableInt(json['updated_at']),
    );
  }

  String get plainContent => stripHtmlAndMarkdown(content);
}

@immutable
class V2BoardPlanPrice {
  final String periodKey;
  final String label;
  final int priceCents;

  const V2BoardPlanPrice({
    required this.periodKey,
    required this.label,
    required this.priceCents,
  });
}

@immutable
class V2BoardPlan {
  final int id;
  final String name;
  final String? content;
  final int transferEnableGb;
  final int? speedLimitMbps;
  final int? monthPrice;
  final int? quarterPrice;
  final int? halfYearPrice;
  final int? yearPrice;
  final int? twoYearPrice;
  final int? threeYearPrice;
  final int? onetimePrice;
  final int? resetPrice;
  final bool show;
  final bool renew;

  const V2BoardPlan({
    required this.id,
    required this.name,
    this.content,
    this.transferEnableGb = 0,
    this.speedLimitMbps,
    this.monthPrice,
    this.quarterPrice,
    this.halfYearPrice,
    this.yearPrice,
    this.twoYearPrice,
    this.threeYearPrice,
    this.onetimePrice,
    this.resetPrice,
    this.show = true,
    this.renew = true,
  });

  factory V2BoardPlan.fromJson(Map<String, dynamic> json) {
    return V2BoardPlan(
      id: _parseInt(json['id']),
      name: _parseString(json['name']),
      content: _parseNullableString(json['content']),
      transferEnableGb: _parseInt(json['transfer_enable']),
      speedLimitMbps: _parseNullableInt(json['speed_limit']),
      monthPrice: _parseNullableInt(json['month_price']),
      quarterPrice: _parseNullableInt(json['quarter_price']),
      halfYearPrice: _parseNullableInt(json['half_year_price']),
      yearPrice: _parseNullableInt(json['year_price']),
      twoYearPrice: _parseNullableInt(json['two_year_price']),
      threeYearPrice: _parseNullableInt(json['three_year_price']),
      onetimePrice: _parseNullableInt(json['onetime_price']),
      resetPrice: _parseNullableInt(json['reset_price']),
      show: json['show'] == null ? true : _parseBool(json['show']),
      renew: json['renew'] == null ? true : _parseBool(json['renew']),
    );
  }

  List<V2BoardPlanPrice> get availablePrices {
    final entries = <(String, String, int?)>[
      ('month_price', '月付', monthPrice),
      ('quarter_price', '季付', quarterPrice),
      ('half_year_price', '半年付', halfYearPrice),
      ('year_price', '年付', yearPrice),
      ('two_year_price', '两年付', twoYearPrice),
      ('three_year_price', '三年付', threeYearPrice),
      ('onetime_price', '一次性', onetimePrice),
      ('reset_price', '重置流量', resetPrice),
    ];
    return [
      for (final (key, label, price) in entries)
        if (price != null && price > 0)
          V2BoardPlanPrice(periodKey: key, label: label, priceCents: price),
    ];
  }

  String get plainContent => stripHtmlAndMarkdown(content ?? '');
}

@immutable
class V2BoardAccountState {
  final bool initialized;
  final bool loading;
  final bool syncingSubscription;
  final String? error;
  final V2BoardSession? session;
  final V2BoardGuestConfig? guestConfig;
  final V2BoardUserInfo? userInfo;
  final V2BoardSubscribe? subscribe;
  final List<V2BoardNotice> notices;
  final List<V2BoardPlan> plans;
  final DateTime? lastSyncedAt;

  const V2BoardAccountState({
    this.initialized = false,
    this.loading = false,
    this.syncingSubscription = false,
    this.error,
    this.session,
    this.guestConfig,
    this.userInfo,
    this.subscribe,
    this.notices = const [],
    this.plans = const [],
    this.lastSyncedAt,
  });

  bool get isLoggedIn => session != null && session!.authData.isNotEmpty;

  String get email =>
      (userInfo?.email.isNotEmpty == true ? userInfo!.email : null) ??
      (subscribe?.email.isNotEmpty == true ? subscribe!.email : null) ??
      session?.email ??
      '';

  int get usedBytes => (subscribe?.upload ?? 0) + (subscribe?.download ?? 0);

  int get totalBytes {
    final subTotal = subscribe?.transferEnable ?? 0;
    if (subTotal > 0) return subTotal;
    return userInfo?.transferEnable ?? 0;
  }

  int get remainingBytes {
    final diff = totalBytes - usedBytes;
    return diff > 0 ? diff : 0;
  }

  double get usageRatio {
    if (totalBytes <= 0) return 0;
    return (usedBytes / totalBytes).clamp(0.0, 1.0);
  }

  int? get expiredAt => subscribe?.expiredAt ?? userInfo?.expiredAt;

  int? get activePlanId => subscribe?.planId ?? userInfo?.planId;

  bool get isExpired {
    final exp = expiredAt;
    if (exp == null || exp <= 0) return false;
    return DateTime.fromMillisecondsSinceEpoch(exp * 1000)
        .isBefore(DateTime.now());
  }

  String get planDisplayName {
    final fromSub = subscribe?.planName;
    if (fromSub != null && fromSub.isNotEmpty) {
      return fromSub;
    }
    final id = activePlanId;
    if (id != null) {
      for (final plan in plans) {
        if (plan.id == id) {
          return plan.name;
        }
      }
    }
    return activePlanId == null ? '暂无有效套餐' : '当前套餐 #$id';
  }

  V2BoardAccountState copyWith({
    bool? initialized,
    bool? loading,
    bool? syncingSubscription,
    String? error,
    bool clearError = false,
    V2BoardSession? session,
    bool clearSession = false,
    V2BoardGuestConfig? guestConfig,
    V2BoardUserInfo? userInfo,
    bool clearAccountData = false,
    V2BoardSubscribe? subscribe,
    List<V2BoardNotice>? notices,
    List<V2BoardPlan>? plans,
    DateTime? lastSyncedAt,
  }) {
    return V2BoardAccountState(
      initialized: initialized ?? this.initialized,
      loading: loading ?? this.loading,
      syncingSubscription: syncingSubscription ?? this.syncingSubscription,
      error: clearError ? null : (error ?? this.error),
      session: clearSession ? null : (session ?? this.session),
      guestConfig: guestConfig ?? this.guestConfig,
      userInfo: clearAccountData ? null : (userInfo ?? this.userInfo),
      subscribe: clearAccountData ? null : (subscribe ?? this.subscribe),
      notices: clearAccountData ? const [] : (notices ?? this.notices),
      plans: clearAccountData ? const [] : (plans ?? this.plans),
      lastSyncedAt:
          clearAccountData ? null : (lastSyncedAt ?? this.lastSyncedAt),
    );
  }
}

String formatTrafficBytes(int bytes) {
  if (bytes <= 0) return '0 B';
  const units = ['B', 'KB', 'MB', 'GB', 'TB'];
  var value = bytes.toDouble();
  var index = 0;
  while (value >= 1024 && index < units.length - 1) {
    value /= 1024;
    index++;
  }
  final fixed = index >= 3
      ? value.toStringAsFixed(2)
      : (index >= 1 ? value.toStringAsFixed(1) : value.toStringAsFixed(0));
  return '$fixed ${units[index]}';
}

String formatCnyCents(int cents) {
  return '¥${(cents / 100).toStringAsFixed(2)}';
}

String formatUnixTimestamp(int? unixSeconds, {bool dateOnly = false}) {
  if (unixSeconds == null || unixSeconds <= 0) {
    return '长期有效';
  }
  final dt = DateTime.fromMillisecondsSinceEpoch(unixSeconds * 1000);
  final y = dt.year.toString().padLeft(4, '0');
  final m = dt.month.toString().padLeft(2, '0');
  final d = dt.day.toString().padLeft(2, '0');
  if (dateOnly) {
    return '$y-$m-$d';
  }
  final hh = dt.hour.toString().padLeft(2, '0');
  final mm = dt.minute.toString().padLeft(2, '0');
  return '$y-$m-$d $hh:$mm';
}

String formatExpiryStatus(int? unixSeconds, {required bool hasPlan}) {
  if (!hasPlan) {
    return '未订阅';
  }
  if (unixSeconds == null || unixSeconds <= 0) {
    return '长期有效';
  }
  final expiry = DateTime.fromMillisecondsSinceEpoch(unixSeconds * 1000);
  final dateText = formatUnixTimestamp(unixSeconds, dateOnly: true);
  final diff = expiry.difference(DateTime.now());
  if (diff.isNegative) {
    return '$dateText（已过期）';
  }
  final days = diff.inDays;
  if (days == 0) {
    return '$dateText（不足 1 天）';
  }
  return '$dateText（剩余 $days 天）';
}

String stripHtmlAndMarkdown(String raw) {
  if (raw.trim().isEmpty) return '';
  final text = raw
      .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
      .replaceAll(RegExp(r'</(p|div|li|h[1-6]|tr)>', caseSensitive: false), '\n')
      .replaceAll(RegExp(r'<li[^>]*>', caseSensitive: false), '• ')
      .replaceAll(RegExp(r'<[^>]+>'), '')
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&amp;', '&')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll(RegExp(r'\*\*([^*]+)\*\*'), r'$1')
      .replaceAll(RegExp(r'`([^`]+)`'), r'$1')
      .replaceAll(RegExp(r'^\s{0,3}#{1,6}\s+', multiLine: true), '')
      .replaceAll(RegExp(r'\r\n?'), '\n')
      .replaceAll(RegExp(r'\n{3,}'), '\n\n');
  return text.trim();
}

String resolvePanelUrl(String url, {String baseUrl = yexingBaseUrl}) {
  final trimmed = url.trim();
  if (trimmed.isEmpty) return baseUrl;
  final parsed = Uri.tryParse(trimmed);
  if (parsed != null && parsed.hasScheme && parsed.host.isNotEmpty) {
    return trimmed;
  }
  return Uri.parse(baseUrl).resolve(trimmed).toString();
}

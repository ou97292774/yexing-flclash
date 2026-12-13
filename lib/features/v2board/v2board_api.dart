import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:fl_clash/common/constant.dart';
import 'package:fl_clash/common/request.dart';

import 'v2board_models.dart';

class V2BoardApiException implements Exception {
  final String message;
  final int? statusCode;

  const V2BoardApiException(this.message, {this.statusCode});

  bool get isUnauthorized => statusCode == 401 || statusCode == 403;

  @override
  String toString() => message;
}

class V2BoardApiClient {
  final String baseUrl;
  final Dio _directDio;
  final Dio _fallbackDio;

  V2BoardApiClient({
    this.baseUrl = yexingBaseUrl,
    Dio? directDio,
    Dio? fallbackDio,
  }) : _directDio = directDio ?? _createDirectDio(baseUrl),
       _fallbackDio = fallbackDio ?? _createFallbackDio(baseUrl);

  static Dio _createDirectDio(String baseUrl) {
    final dio = Dio(
      BaseOptions(
        baseUrl: '$baseUrl/api/v1',
        connectTimeout: const Duration(seconds: 15),
        receiveTimeout: const Duration(seconds: 20),
        headers: const {
          'Accept': 'application/json',
          'User-Agent': browserUa,
        },
      ),
    );
    dio.httpClientAdapter = IOHttpClientAdapter(
      createHttpClient: () => HttpClient()..findProxy = (_) => 'DIRECT',
    );
    return dio;
  }

  static Dio _createFallbackDio(String baseUrl) {
    final dio = Dio(
      BaseOptions(
        baseUrl: '$baseUrl/api/v1',
        connectTimeout: const Duration(seconds: 15),
        receiveTimeout: const Duration(seconds: 20),
        headers: const {
          'Accept': 'application/json',
          'User-Agent': browserUa,
        },
      ),
    );
    dio.httpClientAdapter = request.dio.httpClientAdapter;
    return dio;
  }

  Future<dynamic> _send({
    required String method,
    required String path,
    String? authData,
    Map<String, dynamic>? body,
    Map<String, dynamic>? query,
  }) async {
    final options = Options(
      method: method,
      headers: {
        if (authData != null && authData.isNotEmpty) 'Authorization': authData,
      },
      validateStatus: (status) => status != null && status < 600,
    );

    Response<dynamic> response;
    try {
      response = await _directDio.request<dynamic>(
        path,
        data: body,
        queryParameters: query,
        options: options,
      );
    } on DioException catch (error) {
      if (!_shouldRetryViaFallback(error)) {
        throw _mapDioException(error);
      }
      try {
        response = await _fallbackDio.request<dynamic>(
          path,
          data: body,
          queryParameters: query,
          options: options,
        );
      } on DioException catch (fallbackError) {
        throw _mapDioException(fallbackError);
      }
    }

    final statusCode = response.statusCode ?? 0;
    final decoded = _decodeBody(response.data);
    if (statusCode >= 200 && statusCode < 300) {
      if (decoded is Map<String, dynamic> && decoded.containsKey('data')) {
        return decoded['data'];
      }
      return decoded;
    }

    throw V2BoardApiException(
      _extractErrorMessage(decoded, statusCode),
      statusCode: statusCode,
    );
  }

  bool _shouldRetryViaFallback(DioException error) {
    return error.type == DioExceptionType.connectionTimeout ||
        error.type == DioExceptionType.connectionError ||
        error.type == DioExceptionType.unknown;
  }

  V2BoardApiException _mapDioException(DioException error) {
    final status = error.response?.statusCode;
    final decoded = _decodeBody(error.response?.data);
    final extracted = _extractErrorMessage(decoded, status);
    if (extracted.isNotEmpty && status != null) {
      return V2BoardApiException(extracted, statusCode: status);
    }
    return switch (error.type) {
      DioExceptionType.connectionTimeout ||
      DioExceptionType.sendTimeout ||
      DioExceptionType.receiveTimeout =>
        const V2BoardApiException('连接夜行服务器超时，请检查网络后重试'),
      DioExceptionType.connectionError =>
        const V2BoardApiException('无法连接到夜行服务器，请检查网络连接'),
      _ => V2BoardApiException(error.message ?? '网络请求失败，请稍后重试'),
    };
  }

  dynamic _decodeBody(dynamic raw) {
    if (raw is Map<String, dynamic> || raw is List) {
      return raw;
    }
    if (raw is Map) {
      return Map<String, dynamic>.from(raw);
    }
    if (raw is String && raw.trim().isNotEmpty) {
      try {
        return jsonDecode(raw);
      } catch (_) {
        return raw;
      }
    }
    return null;
  }

  String _extractErrorMessage(dynamic decoded, int? statusCode) {
    if (decoded is Map) {
      final errors = decoded['errors'];
      if (errors is Map && errors.isNotEmpty) {
        final firstValue = errors.values.first;
        if (firstValue is List && firstValue.isNotEmpty) {
          final text = firstValue.first?.toString().trim() ?? '';
          if (text.isNotEmpty) return text;
        } else if (firstValue != null && firstValue.toString().isNotEmpty) {
          return firstValue.toString();
        }
      }
      final message = decoded['message']?.toString().trim();
      if (message != null && message.isNotEmpty) {
        return message;
      }
    }
    if (statusCode == 401 || statusCode == 403) {
      return '登录状态已失效，请重新登录';
    }
    if (statusCode == 422) {
      return '提交的信息格式有误，请检查后重试';
    }
    if (statusCode == 429) {
      return '操作过于频繁，请稍后再试';
    }
    if (statusCode != null && statusCode >= 500) {
      return '服务器暂时不可用（HTTP $statusCode）';
    }
    return '请求失败${statusCode == null ? '' : '（HTTP $statusCode）'}';
  }

  Map<String, dynamic> _asMap(dynamic data, String context) {
    if (data is Map<String, dynamic>) return data;
    if (data is Map) return Map<String, dynamic>.from(data);
    throw V2BoardApiException('解析$context响应失败');
  }

  Future<V2BoardGuestConfig> fetchGuestConfig() async {
    final data = await _send(method: 'GET', path: '/guest/comm/config');
    return V2BoardGuestConfig.fromJson(_asMap(data, '站点配置'));
  }

  Future<void> sendEmailVerify(String email) async {
    await _send(
      method: 'POST',
      path: '/passport/comm/sendEmailVerify',
      body: {'email': email.trim()},
    );
  }

  Future<V2BoardSession> login({
    required String email,
    required String password,
  }) async {
    final data = await _send(
      method: 'POST',
      path: '/passport/auth/login',
      body: {'email': email.trim(), 'password': password},
    );
    final map = _asMap(data, '登录');
    final session = V2BoardSession.fromJson({
      ...map,
      'email': email.trim(),
    });
    if (session.authData.isEmpty) {
      throw const V2BoardApiException('登录响应缺少认证凭据');
    }
    return session;
  }

  Future<V2BoardSession> register({
    required String email,
    required String password,
    String? inviteCode,
    String? emailCode,
  }) async {
    final body = <String, dynamic>{
      'email': email.trim(),
      'password': password,
      if (inviteCode != null && inviteCode.trim().isNotEmpty)
        'invite_code': inviteCode.trim(),
      if (emailCode != null && emailCode.trim().isNotEmpty)
        'email_code': emailCode.trim(),
    };
    final data = await _send(
      method: 'POST',
      path: '/passport/auth/register',
      body: body,
    );
    final map = _asMap(data, '注册');
    final session = V2BoardSession.fromJson({
      ...map,
      'email': email.trim(),
    });
    if (session.authData.isEmpty) {
      throw const V2BoardApiException('注册成功，请使用新账号登录');
    }
    return session;
  }

  Future<void> forgetPassword({
    required String email,
    required String password,
    required String emailCode,
  }) async {
    await _send(
      method: 'POST',
      path: '/passport/auth/forget',
      body: {
        'email': email.trim(),
        'password': password,
        'email_code': emailCode.trim(),
      },
    );
  }

  Future<V2BoardUserInfo> fetchUserInfo(String authData) async {
    final data = await _send(
      method: 'GET',
      path: '/user/info',
      authData: authData,
    );
    return V2BoardUserInfo.fromJson(_asMap(data, '用户信息'));
  }

  Future<V2BoardSubscribe> fetchSubscribe(String authData) async {
    final data = await _send(
      method: 'GET',
      path: '/user/getSubscribe',
      authData: authData,
    );
    return V2BoardSubscribe.fromJson(_asMap(data, '订阅信息'));
  }

  Future<List<V2BoardNotice>> fetchNotices(String authData) async {
    final data = await _send(
      method: 'GET',
      path: '/user/notice/fetch',
      authData: authData,
    );
    if (data is! List) return const [];
    return [
      for (final item in data)
        if (item is Map)
          V2BoardNotice.fromJson(Map<String, dynamic>.from(item)),
    ];
  }

  Future<List<V2BoardPlan>> fetchPlans(String authData) async {
    final data = await _send(
      method: 'GET',
      path: '/user/plan/fetch',
      authData: authData,
    );
    if (data is! List) return const [];
    return [
      for (final item in data)
        if (item is Map)
          V2BoardPlan.fromJson(Map<String, dynamic>.from(item)),
    ];
  }

  Future<String> resetSubscriptionLink(String authData) async {
    final data = await _send(
      method: 'GET',
      path: '/user/resetSecurity',
      authData: authData,
    );
    return data?.toString() ?? '';
  }

  Future<String> getQuickLoginUrl(
    String authData, {
    String redirect = 'plan',
  }) async {
    final data = await _send(
      method: 'POST',
      path: '/passport/auth/getQuickLoginUrl',
      authData: authData,
      body: {'redirect': redirect},
    );
    final rawUrl = data?.toString().trim() ?? '';
    if (rawUrl.isEmpty) {
      throw const V2BoardApiException('未获取到免密登录链接');
    }
    return resolvePanelUrl(rawUrl, baseUrl: baseUrl);
  }
}

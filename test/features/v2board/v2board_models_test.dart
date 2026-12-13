import 'package:fl_clash/common/constant.dart';
import 'package:fl_clash/common/package.dart';
import 'package:fl_clash/features/v2board/v2board_models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';

void main() {
  group('V2Board models and helpers', () {
    test('parses guest config with disabled and enabled email whitelist', () {
      final disabled = V2BoardGuestConfig.fromJson(const {
        'is_email_verify': 0,
        'is_invite_force': 0,
        'email_whitelist_suffix': 0,
        'app_description': '夜行',
      });
      expect(disabled.isEmailVerify, isFalse);
      expect(disabled.isInviteForce, isFalse);
      expect(disabled.emailWhitelistSuffix, isEmpty);
      expect(disabled.appDescription, '夜行');

      final enabled = V2BoardGuestConfig.fromJson(const {
        'is_email_verify': 1,
        'is_invite_force': 1,
        'email_whitelist_suffix': ['gmail.com', 'qq.com'],
      });
      expect(enabled.isEmailVerify, isTrue);
      expect(enabled.isInviteForce, isTrue);
      expect(enabled.emailWhitelistSuffix, ['gmail.com', 'qq.com']);
    });

    test('parses plan prices and traffic quota', () {
      final plan = V2BoardPlan.fromJson(const {
        'id': 3,
        'name': '标准套餐',
        'transfer_enable': 200,
        'speed_limit': 500,
        'month_price': 1500,
        'quarter_price': 4200,
        'year_price': null,
        'onetime_price': 0,
        'content': '<p>高速节点<br/>解锁流媒体</p>',
      });
      expect(plan.id, 3);
      expect(plan.transferEnableGb, 200);
      expect(plan.speedLimitMbps, 500);
      expect(plan.availablePrices.map((p) => p.label).toList(), ['月付', '季付']);
      expect(formatCnyCents(plan.availablePrices.first.priceCents), '¥15.00');
      expect(plan.plainContent, '高速节点\n解锁流媒体');
    });

    test('resolves relative and absolute quick login URLs', () {
      expect(
        resolvePanelUrl('/#/login?verify=abc&redirect=plan%2F3'),
        'https://ss.yexing.cfd/#/login?verify=abc&redirect=plan%2F3',
      );
      expect(
        resolvePanelUrl('https://ss.yexing.cfd/#/login?verify=xyz'),
        'https://ss.yexing.cfd/#/login?verify=xyz',
      );
    });

    test('formats traffic bytes cleanly', () {
      expect(formatTrafficBytes(0), '0 B');
      expect(formatTrafficBytes(1024), '1.0 KB');
      expect(formatTrafficBytes(5 * 1024 * 1024 * 1024), '5.00 GB');
    });

    test('keeps ASCII FlClash User-Agent while appName is 夜行', () {
      expect(appName, '夜行');
      final info = PackageInfo(
        appName: appName,
        packageName: packageName,
        version: '0.9.5',
        buildNumber: '1',
      );
      expect(info.ua, startsWith('FlClash/v0.9.5 '));
      expect(info.ua.codeUnits.every((c) => c < 128), isTrue);
    });
  });
}

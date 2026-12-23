import 'dart:convert';
import 'dart:io';

import 'package:fitvoice/router.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

/// Every page of the app must be let through by the web server, or refreshing
/// it would show a 404.
void main() {
  test('both web servers know every page, and nothing else', () {
    final rules = File('web/.htaccess').readAsStringSync();
    final pages = RegExp(
      RegExp(r'RewriteRule (\S+) index\.html \[L\]').firstMatch(rules)![1]!,
    );
    final firebase = jsonDecode(File('firebase.json').readAsStringSync());
    final hosted = RegExp(
      firebase['hosting']['rewrites'][0]['regex'] as String,
    );
    final moved = [
      for (final m in RegExp(r'RewriteRule (\S+) /\S* \[R=301,L\]')
          .allMatches(rules))
        RegExp(m[1]!),
    ];

    final paths = <String>[];
    void walk(List<RouteBase> routes, String parent) {
      for (final route in routes) {
        var path = parent;
        if (route is GoRoute) {
          path = route.path.startsWith('/')
              ? route.path
              : '${parent == '/' ? '' : parent}/${route.path}';
          final page = path.substring(1).replaceAll(RegExp(':[a-z]+'), 'x-1');
          paths.add(page);
        }
        walk(route.routes, path);
      }
    }

    walk(appRouter.configuration.routes, '');
    expect(paths.length, greaterThan(15));
    for (final path in paths.where((p) => p.isNotEmpty)) {
      expect(
        pages.hasMatch(path) || moved.any((m) => m.hasMatch(path)),
        isTrue,
        reason: '/$path is missing from web/.htaccess',
      );
      expect(
        hosted.hasMatch('/$path'),
        isTrue,
        reason: '/$path is missing from firebase.json',
      );
    }
    for (final wrong in ['nonsense', 'plans/nonsense', 'foods', 'history/day']) {
      expect(pages.hasMatch(wrong), isFalse, reason: wrong);
      expect(hosted.hasMatch('/$wrong'), isFalse, reason: wrong);
    }
  });
}

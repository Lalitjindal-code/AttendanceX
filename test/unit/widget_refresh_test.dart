import 'package:attendify/core/utils/widget_refresh.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  tearDown(() => WidgetRefresh.onDataChanged = null);

  test('request is a no-op when no handler is registered', () {
    WidgetRefresh.onDataChanged = null;
    expect(WidgetRefresh.request, returnsNormally);
  });

  test('request invokes the registered handler', () {
    var calls = 0;
    WidgetRefresh.onDataChanged = () => calls++;
    WidgetRefresh.request();
    WidgetRefresh.request();
    expect(calls, 2);
  });

  test('a throwing handler never fails the repository write', () {
    WidgetRefresh.onDataChanged = () => throw StateError('widget down');
    expect(WidgetRefresh.request, returnsNormally);
  });
}
